#!/bin/bash

set -eo pipefail

if false; then
    sudo chmod -R a+rwX /data/huggingface_cache
    sudo setfacl -R -m u:jinma63:rwx,u:custodian:rwx /data/huggingface_cache
    sudo setfacl -R -d -m u:jinma63:rwx,u:custodian:rwx /data/huggingface_cache
fi

if false; then
    for dir in berzeliusampere arrhenius; do
        rsync -aP "berzeliusampere:/home/x_jinma/project_remote_pkq/remote_data/llm2vec/backup/${dir}/" "/Users/jinma63/project/zzzpkqoutput/llm2vec/backup/${dir}/"
    done
    for dir in berzeliusampere arrhenius; do
        rsync -aP "arrhenius:/home/jinma63/project_remote_pkq/remote_data/llm2vec/backup/${dir}/" "/Users/jinma63/project/zzzpkqoutput/llm2vec/backup/${dir}/"
    done
fi

slurm_job_status() {
    bash "$(dirname "${BASH_SOURCE[0]}")/slurm_job_status.sh" "$@"
}

check_gpu() {
    local GPU_TYPE="${1:-}"
    local REQ_FREE="${2:-}"
    if [[ -z "$GPU_TYPE" || -z "$REQ_FREE" ]]; then
        echo "Usage: check_gpu <GPU_TYPE> <MIN_FREE_GPUS>"
        echo "Example: check_gpu T4 4"
        return 2
    fi
    local GPU_TYPE_LC
    GPU_TYPE_LC="$(echo "$GPU_TYPE" | tr '[:upper:]' '[:lower:]')"
    printf "%-15s %-10s %-14s %-8s %-10s\n" "Node" "Total" "Allocated" "Free" "State"
    printf "%-15s %-10s %-14s %-8s %-10s\n" "-----" "-----" "---------" "----" "-----"
    scontrol show node | awk -v RS="" -v type="$GPU_TYPE" -v type_lc="$GPU_TYPE_LC" -v req="$REQ_FREE" '
BEGIN { ok=0; }
{
  node=""; state=""; total=0; alloc=0;

  if (match($0, /NodeName=([^ ]+)/, a)) node=a[1];
  if (match($0, /State=([^ ]+)/, a))    state=a[1];

  if (match($0, "Gres=.*gpu:" type ":([0-9]+)", a)) total=a[1];

  if (match($0, "AllocTRES=.*gres/gpu:" type_lc "=([0-9]+)", b))      alloc=b[1];
  else if (match($0, /AllocTRES=.*gres\/gpu=([0-9]+)/, b))            alloc=b[1];
  else alloc=0;

  if (total > 0) {
    free = total - alloc;
    if (free < 0) free = 0;

    printf "%-15s %-10d %-14d %-8d %-10s\n", node, total, alloc, free, state;

    if (free >= req && tolower(state) !~ /planned/) ok=1;
  }
}
END {
  if (ok) exit 0;
  else exit 1;
}
'
}

dockerfile_to_def() {
    local infile="$1" outfile="$2"
    local from_image="" workdir="/app"
    local envs=() runs=()
    local continued=""

    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ -n "$continued" ]]; then
            line="${line#"${line%%[![:space:]]*}"}"
            continued="${continued%\\}"
            continued="${continued% }"
            continued="${continued} ${line}"
            if [[ ! "$line" =~ \\[[:space:]]*$ ]]; then
                continued="${continued%\\}"
                continued="${continued% }"
                runs+=("${continued}")
                continued=""
            fi
            continue
        fi
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ -z "${line// /}" ]] && continue
        if [[ "$line" =~ ^FROM[[:space:]]+(.*) ]]; then
            from_image="${BASH_REMATCH[1]}"
        elif [[ "$line" =~ ^ENV[[:space:]]+(.*) ]]; then
            envs+=("${BASH_REMATCH[1]}")
        elif [[ "$line" =~ ^RUN[[:space:]]+(.*) ]]; then
            local cmd="${BASH_REMATCH[1]}"
            if [[ "$cmd" =~ \\[[:space:]]*$ ]]; then
                continued="$cmd"
            else
                runs+=("$cmd")
            fi
        elif [[ "$line" =~ ^WORKDIR[[:space:]]+(.*) ]]; then
            workdir="${BASH_REMATCH[1]}"
        fi
    done <"$infile"

    {
        echo "Bootstrap: docker"
        echo "From: ${from_image}"
        echo ""
        if [[ ${#envs[@]} -gt 0 ]]; then
            echo "%environment"
            for e in "${envs[@]}"; do
                echo "    export $e"
            done
            echo ""
        fi
        echo "%post"
        for r in "${runs[@]}"; do
            echo "    $r"
        done
        echo "    mkdir -p ${workdir}"
    } >"$outfile"
    echo "Generated def file: $outfile (from $infile)"
}

_remote_setup() {
    echo ~
    echo ${RUN_DIR_HOME}
    if [[ ~ == ${RUN_DIR_HOME} ]]; then
        echo "~ equal to run dir home"
        exit
    fi
    source ${RUN_DIR_HOME}/project_remote_pkq/project_nogit/common_tools/useful_on_remote/common_tokens.sh

    mkdir -p ${RUN_DIR_HOME}/project_remote_pkq/${RUN_PROJ}/pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}

    if [[ ! -L ~/.cache ]]; then
        mkdir -p ${RUN_DIR_HOME}/project_remote_pkq/remote_data/cache
        rm -rf ~/.cache
        ln -s ${RUN_DIR_HOME}/project_remote_pkq/remote_data/cache ~/.cache
        echo "symlink created"
    fi

    if [[ -d /data && ${PKQ_MODE} == "remotedocker"* ]]; then
        # failure inside the if block will just not stop, regardless of set -e
        mkdir -p /data/huggingface_cache
        mkdir -p ${RUN_DIR_HOME}/.cache
        tmpcache=${RUN_DIR_HOME}/.cache/huggingface
        if [[ ! -L ${tmpcache} ]]; then
            echo "create link ${tmpcache}"
            false || { docker run --rm -v ${tmpcache}:/mnt alpine rm -rf /mnt && ln -s /data/docker ${tmpcache} && echo "hard remove, check"; }
            # if using () here, will create a subshell, and exit only exit subshell
        fi

        mkdir -p /data/docker
        mkdir -p ${RUN_DIR_HOME}/.local/share
        tmpcache=${RUN_DIR_HOME}/.local/share/docker
        if [[ ! -L ${tmpcache} ]]; then
            echo "create link ${tmpcache}"
            systemctl --user stop docker && rootlesskit rm -rf ~/.local/share/docker && ln -s /data/docker ${tmpcache} && systemctl --user restart docker && echo "hard remove, check"
        fi
    fi
    mkdir -p pkq_configs/logs_${PKQ_RUN_START_TIME}
    mkdir -p pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}
    sleep 1

    export PYTHONUNBUFFERED=1
    export RUN_BACKGROUND_PKQ=1
    rm pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh || echo "no remote2.sh"
    rm remotepkq3.sh || echo "no remotepkq3.sh"
    if [ -n ${PKQ_PYTHON} ]; then
        if [[ ${PKQ_MODE} == "remotenone" ]]; then
            cat >pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh <<'EOF'
eval "$(${RUN_DIR_HOME}/miniconda3/bin/conda shell.bash hook)"
EOF

        elif [[ ${PKQ_MODE} == "remoteslurm" ]]; then
            if [[ -z ${PKQ_GPU_NUM} ]]; then
                PKQ_GPU_NUM=1
            fi
            sinfo # show partitions
            sinfo -a -o "%N %G %f %m"
            # Show all QOS policies and their limits
            # sacctmgr show qos format=Name,MaxWall
            # # Show your specific QOS association
            # sacctmgr show assoc where user=$USER format=User,Account,QOS
            # # Show detailed QOS info for a specific QOS (replace <qos_name> with yours)
            # sacctmgr show qos normal format=Name,MaxWall,MaxSubmit,MaxTRES,MaxTRESPerUser
            PKQ_SLURM_NODES=""
            rm -rf pkq_configs/logs_*

            if [[ ${PKQ_SERVER_NAME} == "berzeliusampere" ]]; then
                # PKQ_SLURM_NODES="--nodelist=node[061-064,065,066-093]" # uncomment for big gpus
                cat >pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh <<'EOF'
if [[ -z ${PKQ_MODULES} ]]; then
export PKQ_MODULES="Miniforge3 buildenv-gcccuda/12.4.1-gcc13.3.0"
fi
export PKQ_LOGIN_MODULES=${PKQ_MODULES}
EOF
                if (("${PKQ_GPU_NUM}" == "0")); then
                    PKQ_PARTITION="berzelius-cpu"
                    [[ -z ${CPUS_PER_TASK} ]] && export CPUS_PER_TASK=32
                    [[ -z ${MEM_PER_TASK} ]] && export MEM_PER_TASK="128G"

                else
                    [[ -z ${CPUS_PER_TASK} ]] && export CPUS_PER_TASK=$((8 * PKQ_GPU_NUM))
                    [[ -z ${MEM_PER_TASK} ]] && export MEM_PER_TASK="$((80 * PKQ_GPU_NUM))G"
                    PKQ_PARTITION="berzelius"
                    export TORCH_CUDA_ARCH_LIST="9.0"
                fi

                PKQ_SLURM_PROJ="berzelius-2026-243"
            elif [[ ${PKQ_SERVER_NAME} == "berzeliushopper" ]]; then
                cat >pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh <<'EOF'
if [[ -z ${PKQ_MODULES} ]]; then
export PKQ_MODULES="Miniforge3"
fi
export PKQ_LOGIN_MODULES=${PKQ_MODULES}
EOF
                if (("${PKQ_GPU_NUM}" == "0")); then
                    PKQ_PARTITION="berzelius-hopper-cpu"
                    [[ -z ${CPUS_PER_TASK} ]] && export CPUS_PER_TASK=32
                    [[ -z ${MEM_PER_TASK} ]] && export MEM_PER_TASK="128G"

                else
                    [[ -z ${CPUS_PER_TASK} ]] && export CPUS_PER_TASK=$((8 * PKQ_GPU_NUM))
                    [[ -z ${MEM_PER_TASK} ]] && export MEM_PER_TASK="$((80 * PKQ_GPU_NUM))G"
                    PKQ_PARTITION="berzelius-hopper"
                    export TORCH_CUDA_ARCH_LIST="9.0"
                fi

                PKQ_SLURM_PROJ="berzelius-2026-243"
            elif [[ ${PKQ_SERVER_NAME} == "arrhenius" ]]; then
                cat >pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh <<'EOF'
if [[ -z ${PKQ_MODULES} ]]; then
export PKQ_MODULES="GPU/Miniforge/26.9.4-1-eb"
fi
export PKQ_LOGIN_MODULES="Miniforge/26.3.2-2-eb"
export PKQ_ARCH="aarch64"
EOF
                if (("${PKQ_GPU_NUM}" == "0")); then
                    PKQ_PARTITION="cpu"
                    [[ -z ${CPUS_PER_TASK} ]] && export CPUS_PER_TASK=32
                    [[ -z ${MEM_PER_TASK} ]] && export MEM_PER_TASK="128G"

                else
                    [[ -z ${CPUS_PER_TASK} ]] && export CPUS_PER_TASK=$((8 * PKQ_GPU_NUM))
                    [[ -z ${MEM_PER_TASK} ]] && export MEM_PER_TASK="$((80 * PKQ_GPU_NUM))G"
                    export TORCH_CUDA_ARCH_LIST="9.0"
                    PKQ_PARTITION="gpu"
                fi
                PKQ_SLURM_PROJ="naiss2026-3-658-gpu"
            fi

            cat >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh <<'EOF'
module --force purge
module load ${PKQ_LOGIN_MODULES}
PKQTMP=${RUN_DIR_HOME}/pkqcondaenv/pkqbase
if [[ ! -d ${PKQTMP} ]]; then
    conda create -p ${PKQTMP} pip -y
fi
conda activate ${PKQTMP}
which python
python --version
which pip
pip install huggingface_hub
if [ -z ${PKQ_CONDAENV} ]; then
    export PKQ_CONDAENV=${RUN_DIR_HOME}/pkqcondaenv/${RUN_PROJ}${PKQ_ARCH}
    export PKQ_WHEELS=${RUN_DIR_HOME}/pkqwheels/${RUN_PROJ}${PKQ_ARCH}
fi
echo "condaenv path ${PKQ_CONDAENV}"
# /proj (and ~/.cache, a link into it) is NFS, where apptainer pull fails with "stale file handle"; /tmp is too small
export APPTAINER_TMPDIR=/dev/shm/${USER}_apptainer_tmp
mkdir -p ${APPTAINER_TMPDIR}
cd ${PKQ_DATA_DIR}
EOF
            #PKQ_CONDAENV is used in slurm_header.sh
            cat pkq_configs/download.sh >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh
            echo 'rm -rf ${APPTAINER_TMPDIR}; unset APPTAINER_TMPDIR' >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh
            echo "cd ${RUN_DIR_HOME}/project_remote_pkq/${RUN_PROJ}" >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh

            cat >remotepkq3.sh <<'EOF'
module --force purge
module load ${PKQ_MODULES}

EOF

        fi

        cat >>remotepkq3.sh <<'EOF'
if [[ ! -d ${PKQ_CONDAENV} ]]; then
    conda create -p ${PKQ_CONDAENV} python=${PKQ_PYTHON} pip -y
fi
conda activate ${PKQ_CONDAENV}
which python
python --version
which pip
EOF
    fi

    if [[ ${PKQ_MODE} == "remotedocker" ]]; then
        cat >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote.sh <<'EOF'
export PKQ_CACHE_DIR=${RUN_DIR_HOME}/.cache
EOF
    fi

    # ~/miniconda3/bin/conda tos accept --override-channels --channel https://repo.anaconda.com/pkgs/main && ~/miniconda3/bin/conda tos accept --override-channels --channel https://repo.anaconda.com/pkgs/r
    if [[ ${PKQ_MODE} == "remotenone" ]]; then

        cat >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh <<'EOF'
if [ ! -d ${RUN_DIR_HOME}/pkqcondaenv/shared_cuda ]; then
    conda create -y -p ${RUN_DIR_HOME}/pkqcondaenv/shared_cuda -c nvidia cuda-toolkit
fi
export CUDA_HOME=${RUN_DIR_HOME}/pkqcondaenv/shared_cuda
export PATH=${CUDA_HOME}/bin:${PATH}
export CPATH=${CUDA_HOME}/targets/x86_64-linux/include:${CPATH}
export LD_LIBRARY_PATH=${CUDA_HOME}/targets/x86_64-linux/lib:${LD_LIBRARY_PATH}
EOF

    fi

    # if [[ ${PKQ_MODE} == "remotedocker" ]]; then
    #     eval "$(grep '^PKQ_CONTAINERS=' "pkq_configs/${PKQ_MODE}/remote_tmps/${PKQ_SERVER_NAME}/${batch_file}" | tail -1)"
    #     clearflag=0
    #     for _ctn in "${PKQ_CONTAINERS[@]}"; do
    #         echo "removing ${_ctn}"
    #         docker rm -f "${_ctn}"
    #         clearflag=1
    #     done
    #     if [[ ${clearflag} == 1 ]]; then
    #         echo "waiting for clearing"
    #         sleep 30
    #     fi
    # fi
    # touch ".submit_marker"
    source pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh
    if [[ -f pkq_configs/remote/template.sh ]]; then
        cat pkq_configs/remote/template.sh >>remotepkq3.sh
    fi
    cat pkq_configs/common.sh >>remotepkq3.sh
    echo "pip list > ${PKQ_CONDAENV}/pkq_packages.txt && exit" >>remotepkq3.sh
    # no interactive session needed when the env of the last run (its pip list) already has every package
    # common.sh installs, at the specified versions
    # PKQ_INTERACTIVE is decided here, not configured: a value from the config is ignored
    # if [[ -n ${PKQ_INTERACTIVE} ]]; then
    #     echo "WARNING: PKQ_INTERACTIVE=${PKQ_INTERACTIVE} from the config is ignored, it is decided automatically"
    # fi
    PKQ_INTERACTIVE=1
    _pkgs_txt=${PKQ_CONDAENV}/pkq_packages.txt
    if [[ ! -f ${_pkgs_txt} ]]; then
        echo "no ${_pkgs_txt} yet, PKQ_INTERACTIVE=1"
    elif _pkgs_check=$(python3 "$(dirname "${BASH_SOURCE[0]}")/check_packages.py" pkq_configs/common.sh "${_pkgs_txt}" 2>&1); then
        [[ -n ${_pkgs_check} ]] && echo "${_pkgs_check}" | sed 's/^/    /'
        echo "all packages of common.sh found in packages.txt, PKQ_INTERACTIVE=0"
        PKQ_INTERACTIVE=0
    else
        echo "packages of common.sh not all in packages.txt, PKQ_INTERACTIVE=1; mismatches:"
        echo "${_pkgs_check}" | sed 's/^/    /'
    fi

    if [[ ${PKQ_INTERACTIVE} == 1 ]]; then
        echo "${PKQ_SERVER_NAME}, ${PKQ_PARTITION}"
        if (("${PKQ_GPU_NUM}" == "0")); then
            interactive -A ${PKQ_SLURM_PROJ} --partition ${PKQ_PARTITION}
        else
            interactive -A ${PKQ_SLURM_PROJ} --partition ${PKQ_PARTITION} --gpus 1
        fi
    fi
    cp ${PKQ_CONDAENV}/pkq_packages.txt pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/pkq_packages.txt

}

if [[ "$1" == *"/local_${2}.sh" ]]; then
    PKQ_RUN_START_TIME=$2
    echo "PKQ_RUN_START_TIME, ${PKQ_RUN_START_TIME}"
    source "$(dirname "${BASH_SOURCE[0]}")/retry_ssh.sh"
    # on any error, scancel every job recorded in ${_jobs_file}
    # lines: server,job_id,run_dir_home,git_branch,local_dir,PKQ_RUN_START_TIME (slurm jobs only)
    _cancel_recorded_jobs() {
        local _rc=$1 _line=$2
        trap - ERR
        echo "ERROR: command failed at line ${_line} (exit code ${_rc})" >&2
        # bg_markfile_fail=${local_dir}/_bg_cmd_fail
        # if [[ -n "${local_dir_pre}" && -s "${_jobs_file}" ]]; then
        #     while IFS=, read -r _srv _jid _rest <&3; do
        #         [[ "${_jid}" =~ ^[0-9]+$ ]] || continue
        #         echo "scancel ${_srv},${_jid}" >&2
        #         _retry_ssh "${_srv}" ssh -o ConnectTimeout=10 -o BatchMode=yes "${_srv}" "scancel ${_jid}" </dev/null || echo "WARNING: scancel ${_srv},${_jid} failed" >&2
        #     done 3<"${_jobs_file}"
        # fi
        _unrecord_run
        exit "${_rc}"
    }
    echo "abspath, $1"
    _project_dir=$(cd "$(dirname "$1")"/../../../ && pwd)

    echo "project_dir, ${_project_dir}"
    if [[ -f "${_project_dir}/pkq_configs/common.sh" ]]; then
        python3 "$(dirname "${BASH_SOURCE[0]}")/dedup_pip.py" "${_project_dir}/pkq_configs/common.sh" --in_place || echo "WARNING: dedup_pip.py failed on ${_project_dir}/pkq_configs/common.sh"
    fi
    _project_name=$(basename "$_project_dir")
    echo "_project_name, $_project_name"
    local_dir_pre="$HOME/project/zzzpkqoutput/${_project_name}"
    # flags from $3 on: "group<N>" on every batch run, "end" on the group's last run
    _group=""
    _group_end=""
    for _flag in "${@:3}"; do
        [[ "${_flag}" =~ ^group[0-9]+$ ]] && _group=${_flag}
        [[ "${_flag}" == "end" ]] && _group_end=1
    done
    # jobs of this group, read by select_running_job.sh at the group's end
    _jobs_file="${local_dir_pre}/remote_job_id${_group}.txt"
    # the group's runs write the jobs file concurrently: append and in-place update under a mkdir lock
    # _have_lock: a trap firing while this run holds the lock must not wait on it (it would wait forever)
    _have_lock=""
    _jobs_lock() {
        until mkdir "${_jobs_file}.lock" 2>/dev/null; do sleep 0.2; done
        _have_lock=1
    }
    _jobs_unlock() {
        rmdir "${_jobs_file}.lock"
        _have_lock=""
    }
    # held from the rsync through the ssh; released on every exit path, or the group's other runs would wait forever
    _rsync_lock_held=""
    _rsync_unlock() {
        if [[ -n "${_rsync_lock_held}" ]]; then
            rmdir "${_rsync_record}.lock" 2>/dev/null || true
            _rsync_lock_held=""
        fi
    }
    # init_nvim_mac.lua waits on this tmux channel (named by the run's tmpdate) to know the run has ended
    _signal_run_end() {
        if [[ -n "${TMUX_PANE}" ]] && command -v tmux >/dev/null; then
            tmux wait-for -S "pkq_run_end_${PKQ_RUN_START_TIME}"
        fi
    }
    # set while this run's line is in the jobs file without a job id
    _recorded=""
    # remove this run's line: select_running_job.sh waits on a line without a job id until it gets one or is gone
    _unrecord_run() {
        _rsync_unlock
        if [[ -n "${_recorded}" && -f "${_jobs_file}" ]]; then
            [[ -n "${_have_lock}" ]] || _jobs_lock
            awk -F, -v t="${PKQ_RUN_START_TIME}" '$6 != t' "${_jobs_file}" >"${_jobs_file}.tmp" &&
                mv "${_jobs_file}.tmp" "${_jobs_file}"
            _jobs_unlock
            _recorded=""
            echo "removed ${PKQ_RUN_START_TIME} from ${_jobs_file}" >&2
            if [[ -n "${PKQ_RUN_START_TIME}" && -d "${local_dir_pre}/${PKQ_RUN_START_TIME}" ]]; then
                mv "${local_dir_pre:?}/${PKQ_RUN_START_TIME}" "${local_dir_pre:?}/${PKQ_RUN_START_TIME}_failed"
            fi
        fi
        _signal_run_end
    }
    _on_interrupt() {
        trap - ERR INT TERM HUP
        echo "ERROR: interrupted" >&2
        _unrecord_run
        exit 130
    }

    PKQ_SERVER_NAME=$(sed -n 's/^export PKQ_SERVER_NAME=//p' "$1" | tail -1)
    export PKQ_SERVER_NAME

    PKQ_MODE=$(sed -n 's/^export PKQ_MODE=//p' "$1" | tail -1)
    if [[ -z ${PKQ_MODE} ]]; then
        PKQ_MODE=remotenone
    fi
    echo "server name, ${PKQ_SERVER_NAME}"
    case "$PKQ_SERVER_NAME" in
    berzelius* | jusuf | juwelscluster | arrhenius)
        PKQ_MODE=remoteslurm
        ;;
    *)
        ;;
    esac

    case "$PKQ_MODE" in
    remoteslurm | remotedocker | remotedockercompose | remotenone)

        ;;
    *)
        echo "ERROR: unknown mode '$PKQ_MODE'"
        exit 1
        ;;
    esac

    case "${PKQ_SERVER_NAME}" in
    juwels | jusuf | juwelscluster)
        export run_dir_home=/p/project1/trustllm-eu/mao4
        ;;
    custodian@*)
        export run_dir_home=/home/custodian
        ;;
    ferragon | greatrawr | balawar)
        export run_dir_home=/home/jinma
        ;;
    alvis*)
        export run_dir_home=/cephyr/users/shuyir/Alvis
        ;;
    berzelius*)
        export run_dir_home=/proj/berzelius-aiics-real/users/x_jinma
        ;;
    arrhenius)
        export run_dir_home=/nobackup/proj/disk/naiss2026-3-658/personal/jinma63
        ;;
    *)
        echo "ERROR: unknown server '$PKQ_SERVER_NAME'"
        exit 1
        ;;
    esac

    # bash common_tools/common_port_forward.sh

    cd $HOME/project
    # server,job_id,run_dir_home,git_branch,local_dir,PKQ_RUN_START_TIME
    trap '_cancel_recorded_jobs $? $LINENO' ERR
    trap _on_interrupt INT TERM HUP
    # if [[ "$3" == "fileupload" ]]; then
    # remote_ts=$(
    #     _retry_ssh "$PKQ_SERVER_NAME" ssh -o ConnectTimeout=10 -o BatchMode=yes "$PKQ_SERVER_NAME" "mkdir -p '${run_dir_home}/project_remote_pkq/last_remote_ts' && date +'%Y-%m-%d %H:%M:%S' | tee '${run_dir_home}/project_remote_pkq/last_remote_ts/${PKQ_RUN_START_TIME}.txt'"
    # )
    # echo "$remote_ts" >"$HOME/project/${_project_name}/pkq_configs/.last_remote_ts"
    # rsync ~/project/<repo> (and its useful_on_remote) to this run's server, into <repo>_<branch>; the branch is the
    # one sync_and_commit_repo.sh wrote, run once by the nvim batch (init_nvim_mac.lua) before its first run
    _rsync_repo() {
        local repo_path=$1 _branch_file="$HOME/project/zzzpkqoutput/$1/git_branch.txt" _branch _remote_dir _tmppath
        if [[ ! -s ${_branch_file} ]]; then
            echo "ERROR: ${_branch_file} not found, sync_and_commit_repo.sh has not run for this batch"
            return 1
        fi
        _branch=$(cat "${_branch_file}")
        _remote_dir="${run_dir_home}/project_remote_pkq/${repo_path}_${_branch}"
        echo "remote dir: ${_remote_dir}"
        (
            cd "$HOME/project/${repo_path}"
            rsync -rlt --no-links --exclude-from="$HOME/project/common_tools/rsync_exclude.txt" ./ "$PKQ_SERVER_NAME":${_remote_dir}/
            _tmppath="/Users/jinma63/Desktop/baidu/project_nogit/${repo_path}/useful_on_remote"
            mkdir -p ${_tmppath}
            if [[ ! -L "./pkq_configs/docs" ]]; then
                if [[ -d "./pkq_configs/docs" ]]; then
                    cp -R ./pkq_configs/docs/. "${_tmppath}/../"
                    rm -rf ./pkq_configs/docs # my alias of rm not work when this script is run by bash meta_script.sh which starts nonlogin and noninteractive session
                fi
                ln -sfn ${_tmppath}/.. ./pkq_configs/docs
            fi
            rsync -av --safe-links ${_tmppath}/ "$PKQ_SERVER_NAME":${_remote_dir}/../project_nogit/useful_on_remote/
        )
    }
    # a batch rsyncs the repos once per run_dir_home; the lock is held through the rsync and the ssh so that the batch's
    # other runs on the same run_dir_home do not submit before the code is there. sync_and_commit_repo.sh clears the record per batch
    _rsync_record="${local_dir_pre}/rsynced_run_dir_home.txt"
    _rsync_needed=1
    if [[ -n "${_group}" ]]; then
        until mkdir "${_rsync_record}.lock" 2>/dev/null; do sleep 0.2; done
        _rsync_lock_held=1
        grep -qxF "${run_dir_home}" "${_rsync_record}" 2>/dev/null && _rsync_needed=""
    fi
    _rsync_ok=1
    if [[ -n "${_rsync_needed}" ]]; then
        _rsync_repo common_tools && _rsync_repo "$_project_name" || _rsync_ok=""
        [[ -n "${_rsync_ok}" && -n "${_group}" ]] && echo "${run_dir_home}" >>"${_rsync_record}"
    else
        echo "repos already rsynced to ${run_dir_home} in this batch, skipping _rsync_repo"
    fi
    [[ -n "${_rsync_ok}" ]]

    if [[ -d /Users/jinma63/project/zzzpkqoutput/${_project_name}/backup ]]; then
        tmp_path=${run_dir_home}/project_remote_pkq/remote_data/${_project_name}/backup
        rsync -a --rsync-path="mkdir -p ${tmp_path} && rsync" /Users/jinma63/project/zzzpkqoutput/${_project_name}/backup/ "$PKQ_SERVER_NAME":${tmp_path}/

    fi

    tmp_path=${run_dir_home}/project_remote_pkq/remote_data/${_project_name}
    rsync -av --rsync-path="mkdir -p ${tmp_path} && rsync" ./tmp_data/cache/ "$PKQ_SERVER_NAME":${tmp_path}/
    [ -n "$(ls -A ./tmp_data/cache/)" ] && mv ./tmp_data/cache/* ./tmp_data/

    tmp_path=${run_dir_home}/project_remote_pkq/project_nogit/common_tools/
    rsync -a --rsync-path="mkdir -p ${tmp_path} && rsync" /Users/jinma63/Desktop/baidu/project_nogit/common_tools/ "$PKQ_SERVER_NAME":${tmp_path}/

    echo "rsync done"

    read -p "Press [Enter] to continue, or any other key to cancel (auto-continue in 5s)..." -r -s -n 1 -t 1 input || input=""

    echo ""

    if [[ -z "$input" ]]; then
        echo "Continuing..."
        # Place your main task commands here
    else
        echo "Canceled."
        _rsync_unlock
        exit 1
    fi
    # exit
    # fi

    { [[ -f "$_project_name/pkq_configs/local_pre.sh" ]] && source "$_project_name/pkq_configs/local_pre.sh" || true; }
    cd ${_project_name}
    _git_branch=$(git -C ./ rev-parse --abbrev-ref HEAD 2>/dev/null)
    last_commit=$(git rev-parse HEAD)
    cd -

    run_dir_remote="${run_dir_home}/project_remote_pkq/${_project_name}_${_git_branch}"
    local_dir="${local_dir_pre}/${PKQ_RUN_START_TIME}"

    mkdir -p "$local_dir"
    nohup_log="${local_dir}/nohup_monitor.log"
    #     ssh "$PKQ_SERVER_NAME" "ss -tlnp 2>/dev/null" | grep -oE '0\.0\.0\.0:[0-9]+' | awk -F: '{print $2}' | sort -un >"$ports_before" || true
    # fi

    info_before_remote="${local_dir}/info_before_remote.txt"
    echo "branch: ${_git_branch} , commit_hash: ${last_commit}" >${info_before_remote}

    _ssh_rc=0

    # record this run before the ssh, with an empty job id filled in once the job is submitted:
    # select_running_job.sh finds a run still stuck in the ssh by its PKQ_RUN_START_TIME and kills it
    if [[ "${PKQ_MODE}" == "remoteslurm" ]]; then
        _jobs_lock
        echo "${PKQ_SERVER_NAME},,${run_dir_home},${_git_branch},${local_dir},${PKQ_RUN_START_TIME}" >>"${_jobs_file}"
        _recorded=1
        _jobs_unlock
    fi

    echo "ssh start"
    # output goes to the terminal and to ${local_dir}/ssh_output.log; stdin stays the terminal, so -t still gets a tty
    ssh -o ConnectTimeout=10 -t "$PKQ_SERVER_NAME" "bash --login ${run_dir_home}/project_remote_pkq/common_tools_pikaq/meta_script.sh ${PKQ_MODE} ${run_dir_home} ${last_commit} ${_project_name} ${_git_branch} $PKQ_SERVER_NAME ${run_dir_remote} ${PKQ_RUN_START_TIME}" 2>&1 | tee "${local_dir}/ssh_output.log" # >>"$nohup_log" 2>&1 &
    # the pipe's status is tee's: re-raise a failed ssh so the ERR trap still fires as before

    _ssh_rc=${PIPESTATUS[0]}
    _rsync_unlock
    [[ ${_ssh_rc} -eq 0 ]] || (exit ${_ssh_rc})
    # a 7th field ssh_done: select_running_job.sh then waits for the job id instead of killing this run's ssh
    if [[ -n "${_recorded}" ]]; then
        _jobs_lock
        awk -F, -v OFS=, -v t="${PKQ_RUN_START_TIME}" '$6 == t { $7 = "ssh_done" } 1' "${_jobs_file}" >"${_jobs_file}.tmp"
        mv "${_jobs_file}.tmp" "${_jobs_file}"
        _jobs_unlock
    fi
    # _ssh_pid=$!
    # (sleep "3600" && kill -TERM "$_ssh_pid" 2>/dev/null && echo "ERROR: SSH timed out" >>"$nohup_log") &
    # _timer_pid=$!
    # wait "$_ssh_pid" 2>/dev/null || _ssh_rc=$?
    # kill "$_timer_pid" 2>/dev/null
    # wait "$_timer_pid" 2>/dev/null || true
    mkdir -p ./${_project_name}/pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}
    run_dir_remote="${run_dir_home}/project_remote_runs/${PKQ_RUN_START_TIME}"
    rsync -a "$PKQ_SERVER_NAME":"${run_dir_remote}/pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}" "./${_project_name}/pkq_configs/remote/remote_tmps/"

    # if [[ $_ssh_rc -ne 0 ]]; then
    #     echo "ERROR: remote setup on $PKQ_SERVER_NAME failed (exit code $_ssh_rc)"
    #     exit $_ssh_rc
    # fi

    if [[ -f "$_project_name/pkq_configs/local_after.sh" ]]; then
        source "$_project_name/pkq_configs/local_after.sh"
    fi

    if [[ "$PKQ_MODE" == "remotedockercompose" ]]; then
        echo " local done"
        _signal_run_end
        exit 0
    fi

    rsync -a --remove-source-files "$PKQ_SERVER_NAME":"${run_dir_remote}/remote_job_id.txt" "${local_dir}/"

    remote_job_id=$(cat "${local_dir}/remote_job_id.txt" 2>/dev/null)

    # only slurm jobs are recorded: a non-slurm job id (e.g. the pid in remotenone) must never reach scancel
    # fill the job id into this run's line, found by its PKQ_RUN_START_TIME
    if [[ -n "${remote_job_id}" && "${PKQ_MODE}" == "remoteslurm" ]]; then
        _jobs_lock
        awk -F, -v OFS=, -v t="${PKQ_RUN_START_TIME}" -v j="${remote_job_id}" '$6 == t { $2 = j } 1' "${_jobs_file}" >"${_jobs_file}.tmp"
        mv "${_jobs_file}.tmp" "${_jobs_file}"
        _recorded=""
        _jobs_unlock
    fi

    echo "Remote job ID: $remote_job_id"
    if [[ -z "${remote_job_id}" || "${PKQ_MODE}" != "remoteslurm" ]]; then
        # no job was submitted: drop the line, or select_running_job.sh would wait on it forever
        _unrecord_run
    else
        _signal_run_end
    fi
    # select_running_job.sh is started by the nvim batch (init_nvim_mac.lua) once every run of the group has finished
elif [[ "$1" == "remote"* ]]; then
    export PKQ_MODE=$1
    shift
    export RUN_DIR_HOME="$1"
    shift
    export PKQ_COMMIT_ID="$1"
    shift
    export RUN_PROJ_NAME="$1"
    shift
    export GIT_BRANCH="$1"
    shift
    export PKQ_SERVER_NAME="${1##*@}"
    shift
    export PKQ_RUN_DIR_REMOTE=$1
    shift
    export PKQ_RUN_START_TIME=$1

    export PKQ_DATA_DIR=${RUN_DIR_HOME}/project_remote_pkq/remote_data/${RUN_PROJ_NAME}
    mkdir -p ${PKQ_DATA_DIR}
    export RUN_PROJ=${RUN_PROJ_NAME}_${GIT_BRANCH}
    cd ${RUN_DIR_HOME}/project_remote_pkq/${RUN_PROJ}
    # this run's own config local_<PKQ_RUN_START_TIME>.sh (batch runs overlap); a shared local.sh is not allowed
    _local_cfg=pkq_configs/remote/remote_tmps/local_${PKQ_RUN_START_TIME}.sh
    if [[ ! -f ${_local_cfg} ]]; then
        echo "ERROR: config ${_local_cfg} not found"
        exit 1
    fi
    echo "config: ${_local_cfg}"
    source ${_local_cfg}
    # the following file is init on local
    mkdir -p pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}
    cat >pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote.sh <<EOF

set -e
# set following vars based on your setting, and then make sure this repo is cloned to ${RUN_DIR_HOME}/project_remote_pkq/${RUN_PROJ}
export RUN_DIR_HOME=
export RUN_PROJ=

EOF
    echo 'cd ${RUN_DIR_HOME}/project_remote_pkq/${RUN_PROJ}' >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote.sh
    cat ${_local_cfg} >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote.sh
    echo "PKQ_PYTHON, ${PKQ_PYTHON}"
    _remote_setup
    if [[ "${PKQ_MODE}" == "remoteslurm" ]]; then

        mkdir -p ${RUN_DIR_HOME}/project_remote_runs/${PKQ_RUN_START_TIME}
        echo "596, PWD, ${PWD}"
        _pkq_excl=(--exclude='.git')
        # "-e ." installs the repo itself, which the run needs, so it is not excluded
        while IFS= read -r _pkq_p; do
            _pkq_excl+=(--exclude="/${_pkq_p}/")
        done < <(awk '{ sub(/#.*/, "") } /pip install/ { for (i = 1; i < NF; i++) if ($i == "-e" || $i == "--editable") { p = $(i + 1); sub(/\[.*/, "", p); sub(/^\.\//, "", p); sub(/\/+$/, "", p); if (p != "" && p != "." && p !~ /:\/\//) print p } }' pkq_configs/common.sh 2>/dev/null)
        echo "run dir excludes: ${_pkq_excl[*]}"
        rsync -a "${_pkq_excl[@]}" ./ ${RUN_DIR_HOME}/project_remote_runs/${PKQ_RUN_START_TIME}/ # this can allow simutaneous run of same project, have to do this after packages are installed, because sometimes may need to install packages from dirs
        cd ${RUN_DIR_HOME}/project_remote_runs/${PKQ_RUN_START_TIME}
        if [[ ${PKQ_NOTEBOOK} == 1 ]]; then
            PKQ_RUN_COMMAND="jupyter lab --MappingKernelManager.cull_idle_timeout=3600 --MappingKernelManager.cull_interval=360 --MappingKernelManager.cull_connected=True --ip=0.0.0.0 --port=18889 --no-browser --allow-root --NotebookApp.token=''"
        fi
        if [[ -z ${PKQ_SLURM_FILE} ]]; then
            PKQ_SLURM_FILE=
        fi
        if [[ -n ${PKQ_GPU_SIZE} ]]; then
            _node_info=$(sinfo -h -N -o "%N %G %f" | sort -u)
            _gpu_size_awk='{size=0; if (match($2, /[0-9]+[gG][bB]/)) size=substr($2, RSTART, RLENGTH-2)+0}'
            _big_info=$(echo "${_node_info}" | awk -v min="${PKQ_GPU_SIZE}" "${_gpu_size_awk} size>=min")
            if [[ -z ${_big_info} ]]; then
                echo "ERROR: no node with GPUs of at least ${PKQ_GPU_SIZE}G"
                return 2>/dev/null
                exit 1
            fi
            _big_nodes=$(echo "${_big_info}" | awk '{print $1}' | sort -u | paste -sd, -)
            echo "nodes with GPUs >= ${PKQ_GPU_SIZE}G: ${_big_nodes}"
            PKQ_SLURM_NODES="--nodelist=${_big_nodes}"
        fi
        cat ${RUN_DIR_HOME}/project_remote_pkq/common_tools_pikaq/slurm_header.sh ${PKQ_SLURM_FILE} ${RUN_DIR_HOME}/project_remote_pkq/common_tools_pikaq/slurm_tail.sh >pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/slurm.sh
        sbatch_args="--signal=B:USR1@120 --time=${PKQ_RUN_TIME} --nodes=${PKQ_NODES_NUM} --output=pkq_configs/logs_${PKQ_RUN_START_TIME}/job-%j.out --error=pkq_configs/logs_${PKQ_RUN_START_TIME}/job-%j.out ${PKQ_SLURM_NODES}"
        # EOF has to be at the start of a line, without anything before it, not even white characters
        # berzelius-2026-50
        # berzelius-2026-243
        if [[ "${PKQ_SERVER_NAME}" == "berzelius"* ]]; then
            sbatch_args="${sbatch_args} --gpus=${PKQ_GPU_NUM} --cpus-per-task=${CPUS_PER_TASK} --mem=${MEM_PER_TASK}  -A ${PKQ_SLURM_PROJ} --partition=${PKQ_PARTITION}"

        elif [[ "${PKQ_SERVER_NAME}" == "arrhenius" ]]; then
            sbatch_args="${sbatch_args} --gres=gpu:${PKQ_GPU_NUM} --cpus-per-task=${CPUS_PER_TASK} --mem=${MEM_PER_TASK}  -A ${PKQ_SLURM_PROJ} --partition=${PKQ_PARTITION}"

        elif [[ "${PKQ_SERVER_NAME}" == "jusuf" ]]; then
            sinfo -o "%P %m %c %l %N" -p batch

            sbatch_args="${sbatch_args} --cpus-per-task=${CPUS_PER_TASK} --mem=${MEM_PER_TASK} --partition=batch -A trustllm-eu"
        else
            if check_gpu A40 ${PKQ_GPU_NUM} >/dev/null; then
                export PKQ_GPU_TYPE=A40
                echo "A40 available"
            elif check_gpu T4 ${PKQ_GPU_NUM} >/dev/null; then
                export PKQ_GPU_TYPE=T4
                echo "T4 available"
            else
                echo "no gpu available"
                return 2>/dev/null
                exit 1
            fi
            echo "GPU_TYPE: $PKQ_GPU_TYPE"
            echo "COMMIT:   $PKQ_COMMIT_ID"

            if (("${PKQ_GPU_NUM}" == "0")); then
                GPU_FLAG="--constraint=NOGPU"
            else
                GPU_FLAG="--gpus-per-node=${PKQ_GPU_TYPE}:${PKQ_GPU_NUM}"
            fi
            if [[ "${PKQ_SERVER_NAME}" == "juwelscluster" ]]; then
                GPU_FLAG="--gres=gpu:${PKQ_GPU_NUM}"
                CPUS_PER_TASK_FLAG="--cpus-per-task=${CPUS_PER_TASK}"
            fi
            sbatch_args="${sbatch_args} ${GPU_FLAG} ${CPUS_PER_TASK_FLAG}"

        fi

        cat pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote.sh pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote2.sh remotepkq3.sh >pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote_all.sh
        echo "sbatch ${sbatch_args} pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/slurm.sh" >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote_all.sh

        while true; do
            if [[ ! -f "remote_job_id.txt" ]]; then
                echo "cd ${PWD} && sbatch ${sbatch_args} pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/slurm.sh"
                SBATCH_OUT=$(sbatch ${sbatch_args} pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/slurm.sh) || {
                    return 1 2>/dev/null
                    exit 1
                }
                PKQ_JOB_ID=$(echo "${SBATCH_OUT}" | awk '{print $NF}')
                echo "$PKQ_JOB_ID" >"remote_job_id.txt"
                break
            fi
            sleep 2
            echo "wait for remote_job_id.txt to be deleted"
        done

        # export -f slurm_job_status
        # nohup bash -c "slurm_job_status ${PKQ_JOB_ID}" >pkqlogs/${PKQ_RUN_START_TIME}/job_out.log 2>&1 & # if using stdout rather than redirct, the ssh will hold even using disown
        # disown
        # echo "1" >"${PKQ_RUN_START_TIME}".pkq

        # sbatch -A berzelius-2026-50 --partition=berzelius-cpu --cpus-per-task=1 --dependency=afterany:${PKQ_JOB_ID} -t 5 -o /dev/null -e /dev/null --wrap="rm -f ${PKQ_JOB_ID}.txt"
    elif [[ "${PKQ_MODE}" == "remotedockercompose" ]]; then
        cat >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote.sh <<'EOF'
docker compose ${DOCKER_ARGS} up --force-recreate -d 2>&1
EOF
        # Without -d, the docker compose up process would stay in the foreground, streaming container logs until you hit Ctrl+C or the containers stop.
        if [[ -n ${PKQ_COMPOSE_PRE} ]]; then
            eval "${PKQ_COMPOSE_PRE}"
        fi
        sleep 1
        PKQ_JOB_ID=$(docker compose ps -q)
        echo "docker rm -f ${PKQ_JOB_ID}"

        cd "${RUN_DIR_HOME}/project_remote_pkq"/"${RUN_PROJ}"
        # echo "current dir ${PWD}"
        # # cd - >/dev/null
        # export COMPOSE_DIR="llm_services/${MODEL_DIR}"
        # if [[ ! -d ${COMPOSE_DIR} ]]; then
        #     export COMPOSE_DIR="./"
        # fi

        # _compose_dir="${COMPOSE_DIR:-${RUN_DIR_HOME}/project_remote_pkq/${RUN_PROJ}}"
        # trap 'echo "Cancelled — stopping containers..."; docker compose -f "${_compose_dir}/docker-compose.yml" down 2>/dev/null && echo "Containers stopped and removed." || echo "Warning: failed to stop containers."; exit 1' SIGTERM SIGINT
        # _docker_since=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
        # _has_rebuilt=false
        # _loop_start=$(date +%s)
        # _startup_grace=200
        #
        # while true; do
        #     mapfile -t _containers < <(docker compose -f "${_compose_dir}/docker-compose.yml" ps -a --format '{{.Name}}' 2>/dev/null)
        #     if [ ${#_containers[@]} -eq 0 ]; then
        #         echo "ERROR: No containers found for compose project in ${_compose_dir}."
        #         break
        #     fi
        #
        #     _all_healthy=true
        #     _any_failed=false
        #     _failed_container=""
        #
        #     printf "\n--- Container Status ($(date +%H:%M:%S)) ---\n"
        #     printf "%-30s %-12s %-12s\n" "CONTAINER" "STATUS" "HEALTH"
        #     printf "%-30s %-12s %-12s\n" "-----" "------" "------"
        #
        #     for _cname in "${_containers[@]}"; do
        #         _cstatus=$(docker inspect --format='{{.State.Status}}' "$_cname" 2>/dev/null) || _cstatus="not_found"
        #         _chealth=$(docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}no_healthcheck{{end}}' "$_cname" 2>/dev/null) || _chealth="unknown"
        #         _cerror=$(docker inspect --format='{{.State.Error}}' "$_cname" 2>/dev/null) || _cerror=""
        #
        #         printf "%-30s %-12s %-12s\n" "$_cname" "$_cstatus" "$_chealth"
        #
        #         _elapsed=$(($(date +%s) - _loop_start))
        #         if [[ "$_cstatus" == "exited" || "$_cstatus" == "dead" || "$_cstatus" == "restarting" ]]; then
        #             _any_failed=true
        #             _failed_container="$_cname"
        #         elif [[ "$_chealth" == "unhealthy" && $_elapsed -ge $_startup_grace ]]; then
        #             _any_failed=true
        #             _failed_container="$_cname"
        #         fi
        #
        #         if [[ "$_cstatus" == "created" && -n "$_cerror" ]]; then
        #             _any_failed=true
        #             _failed_container="$_cname"
        #         fi
        #
        #         if [[ "$_chealth" != "healthy" && "$_chealth" != "no_healthcheck" ]]; then
        #             _all_healthy=false
        #         fi
        #         if [[ "$_cstatus" != "running" ]]; then
        #             _all_healthy=false
        #         fi
        #     done
        #
        #     if $_any_failed; then
        #         echo ""
        #         _cfailed_error=$(docker inspect --format='{{.State.Error}}' "$_failed_container" 2>/dev/null)
        #         if [[ -n "$_cfailed_error" ]]; then
        #             echo "ERROR: Container '${_failed_container}' failed to start: ${_cfailed_error}"
        #             break
        #         fi
        #         _cfailed_logs=$(docker logs --since "$_docker_since" --tail 300 "$_failed_container" 2>&1)
        #         if ! $_has_rebuilt && echo "$_cfailed_logs" | grep -qE "No supported CUDA architectures found|ModuleNotFoundError|ImportError|AttributeError"; then
        #             echo "Recoverable error detected in '${_failed_container}' — rebuilding image using no-cache mode..."
        #             docker rm -f "$_failed_container" 2>/dev/null || true
        #             docker compose -f "${_compose_dir}/docker-compose.yml" build --no-cache 2>&1 && docker compose -f "${_compose_dir}/docker-compose.yml" up --force-recreate -d 2>&1
        #             _has_rebuilt=true
        #             _docker_since=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
        #             sleep 5
        #             continue
        #         fi
        #         echo "ERROR: Container '${_failed_container}' is in a bad state. Logs:"
        #         echo "$_cfailed_logs"
        #         break
        #     fi
        #
        #     # rebuild for restarting too many times
        #     if ! $_any_failed; then
        #         for _cname in "${_containers[@]}"; do
        #             _crestart=$(docker inspect --format='{{.RestartCount}}' "$_cname" 2>/dev/null) || _crestart=0
        #             if [[ "$_crestart" -ge 3 ]]; then
        #                 _any_failed=true
        #                 _failed_container="$_cname"
        #                 echo "Container '${_cname}' has restarted ${_crestart} times — treating as failed."
        #                 _cfailed_logs=$(docker logs --since "$_docker_since" --tail 300 "$_failed_container" 2>&1)
        #                 if ! $_has_rebuilt && echo "$_cfailed_logs" | grep -qE "No supported CUDA architectures found|ModuleNotFoundError|ImportError|AttributeError"; then
        #                     echo "Recoverable error detected in '${_failed_container}' — rebuilding image..."
        #                     docker rm -f "$_failed_container" 2>/dev/null || true
        #                     docker compose -f "${_compose_dir}/docker-compose.yml" build --no-cache 2>&1 && docker compose -f "${_compose_dir}/docker-compose.yml" up --force-recreate -d 2>&1
        #                     _has_rebuilt=true
        #                     _docker_since=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
        #                     sleep 5
        #                     break
        #                 fi
        #                 echo "ERROR: Container '${_failed_container}' is crash-looping. Logs:"
        #                 echo "$_cfailed_logs"
        #                 break 2
        #             fi
        #         done
        #         if $_any_failed; then continue; fi
        #     fi
        #
        #     if $_all_healthy; then
        #         echo ""
        #         echo "All services are ready!"
        #         echo "current dir ${PWD}"
        #         _after_hook="pkq_configs/remote_after.sh"
        #         if [[ -f "$_after_hook" ]]; then
        #             source "$_after_hook"
        #             echo "after hook finished"
        #         fi
        #         break
        #     fi
        #
        #     echo "Waiting for all services to become healthy..."
        #     sleep 10
        # done

        _after_hook="pkq_configs/remote_after.sh"
        if [[ -f "$_after_hook" ]]; then
            source "$_after_hook"
            echo "after hook finished"
        fi

    elif [[ "${PKQ_MODE}" == "remotedocker" ]]; then
        cat >>pkq_configs/remote/remote_tmps/${PKQ_SERVER_NAME}/remote.sh <<'EOF'
if [[ ${PKQ_NOTEBOOK} == 1 ]]; then
    echo "ARGS_AFTER_ENTRY:"
    echo "${ARGS_AFTER_ENTRY[@]}"
    docker rm -f pkq_notebook
    sleep 5
#    DOCKER_RUN_ARGS=(--name "pkq_notebook" -p 18889:18889 --entrypoint /bin/bash -v $PWD:/app "${DOCKER_RUN_ARGS[@]}" -c "jupyter labextension disable '@jupyterlab/apputils-extension:announcements' && jupyter lab --ip=0.0.0.0 --port=18889 --no-browser --allow-root --NotebookApp.token=''")
else
    DOCKER_RUN_ARGS=("${DOCKER_RUN_ARGS[@]}" "${ARGS_AFTER_ENTRY[@]}")
fi
echo "docker run args, ${DOCKER_RUN_ARGS[@]}"
if [ -z ${RUN_BACKGROUND_PKQ} ]; then
    docker run "${DOCKER_RUN_ARGS[@]}"
else
    export PKQ_JOB_ID=$(docker run -d "${DOCKER_RUN_ARGS[@]}")
fi
EOF

        cd ${RUN_DIR_HOME}/project_remote_pkq/${RUN_PROJ}

        echo "docker rm -f ${PKQ_JOB_ID}"
        while true; do
            if [[ ! -f "remote_job_id.txt" ]]; then
                echo "$PKQ_JOB_ID" >"remote_job_id.txt"
                break
            fi
            sleep 2
            echo "wait for remote_job_id.txt to be deleted"
        done

        # echo "1" >"${PKQ_RUN_START_TIME}".pkq

        nohup bash -c "cd pkq_configs/logs_${PKQ_RUN_START_TIME}/ && docker logs -f $PKQ_JOB_ID >job_out.log.raw 2>&1 & _lp=\$!; while kill -0 \$_lp 2>/dev/null; do tr '\r' '\n' <job_out.log.raw >job_out.log.tmp && mv -f job_out.log.tmp job_out.log; sleep 10; done; wait \$_lp; tr '\r' '\n' <job_out.log.raw >job_out.log.tmp && mv -f job_out.log.tmp job_out.log; docker ps >> job_out.log; rm -f job_out.log.raw job_out.log.tmp " >/dev/null 2>&1 &
        disown
        echo "docker_container_started"

    elif [[ "${PKQ_MODE}" == "remotenone" ]]; then
        echo ${PWD}
        PKQ_RUN_COMMAND="${PKQ_RUN_COMMAND_PRE} ${PKQ_RUN_COMMAND}"

        kill $(pgrep -f "port=18889") || echo "18889 port free"
        sleep 5

        if [[ ${PKQ_NOTEBOOK} == 1 ]]; then
            PKQ_RUN_COMMAND="jupyter labextension disable '@jupyterlab/apputils-extension:announcements' && CUDA_VISIBLE_DEVICES='${CUDA_VISIBLE_DEVICES}' jupyter lab --MappingKernelManager.cull_idle_timeout=3600 --MappingKernelManager.cull_interval=360 --MappingKernelManager.cull_connected=True --ip=0.0.0.0 --port=18889 --no-browser --allow-root --NotebookApp.token=''"
        fi

        echo "PKQ_RUN_COMMAND, ${PKQ_RUN_COMMAND}"

        CUDA_VISIBLE_DEVICES="${CUDA_VISIBLE_DEVICES}" nohup ${PKQ_RUN_COMMAND} >pkq_configs/logs_${PKQ_RUN_START_TIME}/job_out.log 2>&1 &
        export PKQ_JOB_ID=$!
        disown ${PKQ_JOB_ID}
        cd ${RUN_DIR_HOME}/project_remote_pkq/${RUN_PROJ}

        while true; do
            if [[ ! -f "remote_job_id.txt" ]]; then
                echo "$PKQ_JOB_ID" >"remote_job_id.txt"
                break
            fi
            sleep 2
            echo "wait for remote_job_id.txt to be deleted"
        done
        # echo "1" >"${PKQ_RUN_START_TIME}".pkq

        nohup bash ${RUN_DIR_HOME}/project_remote_pkq/common_tools_pikaq/resource_usage.sh ${PKQ_JOB_ID} >pkq_configs/logs_${PKQ_RUN_START_TIME}/resource_usage.log 2>&1 &
        disown
        echo "ps -ef|grep ${PKQ_JOB_ID}"
        echo "pkill -TERM -P ${PKQ_JOB_ID}"
    fi
    echo "PWD: ${PWD}"
    echo "PKQ_JOB_ID: ${PKQ_JOB_ID}"
    echo "ssh done"

else
    echo "ERROR: unrecognized arguments. Usage:"
    echo "  meta_script.sh /path/to/project/pkq_configs/<mode>.sh  (last line of file: # <server>)"
    echo "  (remote-side call is handled internally)"
    exit 1
fi
