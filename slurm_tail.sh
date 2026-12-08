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
_pkq_parse_batch() {
    read -ra _pkq_w <<< "${PKQ_RUN_COMMAND}"
    local i
    _pkq_bs_i= _pkq_ga_i=
    for i in "${!_pkq_w[@]}"; do
        case ${_pkq_w[i]%%=*} in
            --batch_size|--train_batch_size|--per_device_train_batch_size) _pkq_bs_i=$i ;;
            --gradient_accumulation_steps) _pkq_ga_i=$i ;;
        esac
    done
    [[ -n $_pkq_bs_i && -n $_pkq_ga_i ]] || { echo "$1: no batch size / gradient_accumulation_steps flag in PKQ_RUN_COMMAND."; return 1; }
    [[ ${_pkq_w[_pkq_bs_i]} == *=* ]] && _pkq_bs=${_pkq_w[_pkq_bs_i]#*=} || _pkq_bs=${_pkq_w[_pkq_bs_i+1]}
    [[ ${_pkq_w[_pkq_ga_i]} == *=* ]] && _pkq_ga=${_pkq_w[_pkq_ga_i]#*=} || _pkq_ga=${_pkq_w[_pkq_ga_i+1]}
    [[ $_pkq_bs =~ ^[0-9]+$ && $_pkq_ga =~ ^[0-9]+$ ]] || { echo "$1: non-integer batch size ($_pkq_bs) or gradient_accumulation_steps ($_pkq_ga)."; return 1; }
}
_pkq_write_batch() {
    [[ ${_pkq_w[_pkq_bs_i]} == *=* ]] && _pkq_w[_pkq_bs_i]=${_pkq_w[_pkq_bs_i]%%=*}=$1 || _pkq_w[_pkq_bs_i+1]=$1
    [[ ${_pkq_w[_pkq_ga_i]} == *=* ]] && _pkq_w[_pkq_ga_i]=${_pkq_w[_pkq_ga_i]%%=*}=$2 || _pkq_w[_pkq_ga_i+1]=$2
    PKQ_RUN_COMMAND="${_pkq_w[*]}"
}
_pkq_split_batch() {
    local n=$1 g a b
    _pkq_parse_batch "Multi-GPU split" || return 1
    a=$_pkq_ga; b=$n
    while (( b )); do g=$((a % b)); a=$b; b=$g; done
    # divide gradient_accumulation_steps first so the per-GPU batch size (memory) stays as given
    (( _pkq_bs % (n / a) == 0 )) || { echo "Multi-GPU split: batch size ${_pkq_bs} x gradient_accumulation_steps ${_pkq_ga} is not divisible by ${n} GPUs; command left unchanged."; return 1; }
    echo "Multi-GPU split (${n} GPUs): batch size ${_pkq_bs} -> $((_pkq_bs / (n / a))), gradient_accumulation_steps ${_pkq_ga} -> $((_pkq_ga / a)); global batch size stays $((_pkq_bs * _pkq_ga))."
    _pkq_write_batch $((_pkq_bs / (n / a))) $((_pkq_ga / a))
}
_pkq_shrink_batch() {
    local i p
    _pkq_parse_batch "OOM retry" || return 1
    (( _pkq_bs > 1 )) || { echo "OOM retry: batch size is already 1."; return 1; }
    # divide by the smallest prime factor so bs * ga stays exactly the same
    p=$_pkq_bs
    for (( i = 2; i * i <= _pkq_bs; i++ )); do
        (( _pkq_bs % i == 0 )) && { p=$i; break; }
    done
    echo "OOM retry: batch size ${_pkq_bs} -> $((_pkq_bs / p)), gradient_accumulation_steps ${_pkq_ga} -> $((_pkq_ga * p))."
    _pkq_write_batch $((_pkq_bs / p)) $((_pkq_ga * p))
}

if [[ -z ${PKQ_RUN_COMMAND} ]]; then
    exit_code=0
else
    _pkq_job_out=$(scontrol show job "${SLURM_JOB_ID}" -o 2>/dev/null | grep -o 'StdOut=[^ ]*' | cut -d= -f2-)
    _pkq_ngpu=${SLURM_GPUS_ON_NODE:-${PKQ_GPU_NUM:-1}}
    if [[ $_pkq_ngpu =~ ^[0-9]+$ ]] && (( _pkq_ngpu > 1 )) && _pkq_split_batch "${_pkq_ngpu}"; then
        echo "PKQ_RUN_COMMAND, ${PKQ_RUN_COMMAND}"
    fi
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
    mkdir -p "${_pkq_backup}" && rsync -a ./ "${_pkq_backup}/" 2>&1 && touch ./pkq_run_succeed.flag

else
    echo "Command failed with exit code $exit_code."
fi
