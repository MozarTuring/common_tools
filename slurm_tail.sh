# Copy LIBRARY_PATH to LD_LIBRARY_PATH, but strip stubs dirs —
# CUDA module's stubs/lib64 has fake libnvidia-ml.so/libcuda.so
# that shadow the real driver and break GPU init.
_lib_path_no_stubs=$(echo "${LIBRARY_PATH:-}" | tr ':' '\n' | grep -v '/stubs/' | paste -sd ':')
export LD_LIBRARY_PATH=${_lib_path_no_stubs:+${_lib_path_no_stubs}:}${LD_LIBRARY_PATH:-}
# The pip NVIDIA libs torch was built against (cudnn, cuda_nvrtc, cublas, ...) go first,
# so a module's CUDA (e.g. buildenv-gcccuda/12.4.1 on berzeliusampere) can't shadow them:
# cudnn's runtime-compiled engines fail to load against an older libnvrtc.
_nv_libs=$(ls -d ${PKQ_CONDAENV}${PKQ_ARCH}/lib/python${PKQ_PYTHON}/site-packages/nvidia/*/lib 2>/dev/null | paste -sd ':')
export LD_LIBRARY_PATH=${_nv_libs:+${_nv_libs}:}${LD_LIBRARY_PATH:-}
echo "LD_LIBRARY_PATH, ${LD_LIBRARY_PATH}"
echo "PWD, ${PWD}"
echo "PKQ_RUN_COMMAND, ${PKQ_RUN_COMMAND}"
_pkq_shrink_batch() {
    local -a w
    read -ra w <<< "${PKQ_RUN_COMMAND}"
    local i bs_i= ga_i= bs ga p
    for i in "${!w[@]}"; do
        case ${w[i]%%=*} in
            --batch_size|--train_batch_size|--per_device_train_batch_size) bs_i=$i ;;
            --gradient_accumulation_steps) ga_i=$i ;;
        esac
    done
    [[ -n $bs_i && -n $ga_i ]] || { echo "OOM retry: no batch size / gradient_accumulation_steps flag in PKQ_RUN_COMMAND."; return 1; }
    [[ ${w[bs_i]} == *=* ]] && bs=${w[bs_i]#*=} || bs=${w[bs_i+1]}
    [[ ${w[ga_i]} == *=* ]] && ga=${w[ga_i]#*=} || ga=${w[ga_i+1]}
    [[ $bs =~ ^[0-9]+$ && $ga =~ ^[0-9]+$ ]] || { echo "OOM retry: non-integer batch size ($bs) or gradient_accumulation_steps ($ga)."; return 1; }
    (( bs > 1 )) || { echo "OOM retry: batch size is already 1."; return 1; }
    # divide by the smallest prime factor so bs * ga stays exactly the same
    p=$bs
    for (( i = 2; i * i <= bs; i++ )); do
        (( bs % i == 0 )) && { p=$i; break; }
    done
    echo "OOM retry: batch size ${bs} -> $((bs / p)), gradient_accumulation_steps ${ga} -> $((ga * p))."
    bs=$((bs / p)); ga=$((ga * p))
    [[ ${w[bs_i]} == *=* ]] && w[bs_i]=${w[bs_i]%%=*}=$bs || w[bs_i+1]=$bs
    [[ ${w[ga_i]} == *=* ]] && w[ga_i]=${w[ga_i]%%=*}=$ga || w[ga_i+1]=$ga
    PKQ_RUN_COMMAND="${w[*]}"
}

if [[ -z ${PKQ_RUN_COMMAND} ]]; then
    exit_code=0
else
    _pkq_job_out=$(scontrol show job "${SLURM_JOB_ID}" -o 2>/dev/null | grep -o 'StdOut=[^ ]*' | cut -d= -f2-)
    while true; do
        # byte offset of the job .out before this attempt, so only this attempt's output is checked for OOM
        _pkq_out_offset=$(stat -c %s "${_pkq_job_out}" 2>/dev/null || echo 0)
        srun --ntasks=1 ${PKQ_RUN_COMMAND} &
        wait $!
        exit_code=$?
        [[ $exit_code -ne 0 && -r ${_pkq_job_out} ]] || break
        tail -c +$((_pkq_out_offset + 1)) "${_pkq_job_out}" | grep -qE 'CUDA out of memory|OutOfMemoryError|CUBLAS_STATUS_ALLOC_FAILED' || break
        _pkq_shrink_batch || break
        echo "PKQ_RUN_COMMAND, ${PKQ_RUN_COMMAND}"
    done
fi
remote_dir=${PWD}
echo "slurm remote dir, ${remote_dir}"

if [ $exit_code -eq 0 ]; then
    echo "Command succeeded."
    _pkq_backup="${RUN_DIR_HOME}/project_remote_pkq/remote_data/${RUN_PROJ_NAME}/backup/${PKQ_RUN_START_TIME}"
    # _pkq_list="pkq_configs/logs_${PKQ_RUN_START_TIME}/backup_files.txt"
    # _pkq_a=${PKQ_COMMIT_ID:-HEAD}
    # _pkq_b=$(git rev-parse -q --verify "${_pkq_a}~1" || git hash-object -t tree /dev/null)
    # _pkq_a_time=$(git log -1 --format=%ct "${_pkq_a}")
    # # --diff-filter=d: a deleted file in the list would make rsync exit non-zero and skip the success flag
    # {
    #     git -c core.quotePath=false diff --name-only --diff-filter=d "${_pkq_b}"
    #     git -c core.quotePath=false ls-files --others -z | xargs -0 -r stat -c '%Y %n' | awk -v t="${_pkq_a_time}" '$1 > t { sub(/^[0-9]+ /, ""); print }'
    # } | sort -u >"${_pkq_list}"
    # echo "backup: $(wc -l <"${_pkq_list}") files changed since ${_pkq_b}, listed in ${_pkq_list}"
    # mkdir -p "${_pkq_backup}" && rsync -a --files-from="${_pkq_list}" ./ "${_pkq_backup}/" 2>&1 && touch ./pkq_run_succeed.flag
    _pkq_excl=(--exclude='.*')
    # "-e ." installs the repo itself, which is what gets backed up, so it is not excluded
    while IFS= read -r _pkq_p; do
        _pkq_excl+=(--exclude="/${_pkq_p}/")
    done < <(awk '{ sub(/#.*/, "") } /pip install/ { for (i = 1; i < NF; i++) if ($i == "-e" || $i == "--editable") { p = $(i + 1); sub(/\[.*/, "", p); sub(/^\.\//, "", p); sub(/\/+$/, "", p); if (p != "" && p != "." && p !~ /:\/\//) print p } }' pkq_configs/common.sh 2>/dev/null)
    echo "backup excludes: ${_pkq_excl[*]}"
    mkdir -p "${_pkq_backup}" && rsync -a "${_pkq_excl[@]}" ./ "${_pkq_backup}/" 2>&1 && touch ./pkq_run_succeed.flag

else
    echo "Command failed with exit code $exit_code."
fi
