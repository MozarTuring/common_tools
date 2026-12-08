#!/bin/bash

set -e

if [[ -z "$1" || -z "$2" ]]; then
    echo "Usage: select_running_job.sh <jobs_file> <pkq_mode> <group>"
    exit 1
fi
# the jobs file may not exist yet: started at the group's end, its runs record their lines later
if [[ "$2" != "remoteslurm" ]]; then
    echo "ERROR: unsupported pkq_mode '$2', only remoteslurm is supported"
    exit 1
fi
# resolve "..", the project name is taken from the parent dir
jobs_file="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
PKQ_MODE="$2"
whichgroup=$3
_out_dir="$(dirname "${jobs_file}")"
_project_name=$(basename "${_out_dir}")
_tools_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_tools_dir}/retry_ssh.sh"

# reread the jobs file into _job_lines; the group's runs keep appending to it while this script runs
_read_jobs() {
    _job_lines=()
    [[ -f "${jobs_file}" ]] || return 0
    while IFS= read -r _line || [[ -n "${_line}" ]]; do
        [[ -n "${_line}" ]] && _job_lines+=("${_line}")
    done <"${jobs_file}"
}

_cancel_line() {
    local _cmd _done _waited=0
    IFS=, read -r _srv _jid _rdh _br _ldir _rest <<<"${_job_lines[$1]}"
    [[ -z "${_jid}" ]] && return 0
    # the Terminal window creates this file when scancel is done
    _done=$(mktemp -u "${TMPDIR:-/tmp}/pkq_scancel_${_jid}.XXXXXX")
    _cmd="ssh -o ConnectTimeout=10 ${_srv} 'scancel ${_jid}'; touch ${_done}"
    echo "scancel ${_srv},${_jid} in a Terminal window"
    if ! osascript "${_tools_dir}/run_in_idle_terminal.applescript" "${_cmd}" >/dev/null; then
        echo "WARNING: could not open Terminal, run by hand: ssh -o ConnectTimeout=10 ${_srv} 'scancel ${_jid}'"
        return 1
    fi
    while [[ ! -e "${_done}" ]]; do
        if ((_waited >= 300)); then
            echo "WARNING: scancel ${_srv},${_jid} not done after 300 s, continuing without it"
            return 1
        fi
        # in the background + wait, as in the main loop: a USR1 is handled at once
        sleep 1 &
        wait $! || true
        _waited=$((_waited + 1))
    done
    rm -f "${_done}"
    echo "scancel ${_srv},${_jid} done"
}

# one ssh attempt to $1 (with the stale-ControlMaster reset of _wait_for_ssh), never waits: 0 reachable, 1 not
_ssh_ok() {
    refresh_ssh_auth_sock
    _with_timeout 30 ssh -o ConnectTimeout=10 -o BatchMode=yes "$1" true </dev/null 2>/dev/null && return 0
    _with_timeout 30 ssh -o ControlPath=none -o ConnectTimeout=10 -o BatchMode=yes "$1" true </dev/null 2>/dev/null || return 1
    _clear_stale_control_socket "$1"
    _with_timeout 30 ssh -o ConnectTimeout=10 -o BatchMode=yes "$1" true </dev/null 2>/dev/null
}

# PKQ_RUN_START_TIMEs of the runs handled so far (selected or cancelled); the selected one is never cancelled
_handled=" "
local_dir=""

# pids of meta_script.sh's ssh for the run of server $1 started at $2 (its remote command ends with the start time)
_run_ssh_pids() {
    pgrep -f "ssh -o ConnectTimeout=10 -t $1 bash --login .*/meta_script\.sh .* $2\$" || true
}

# every run of the group except the selected one (none before a selection), reread from the jobs file until each
# line is handled:
#   job id recorded -> scancel the remote job
#   no job id, ssh_done -> wait: meta_script.sh fills in the job id (then scancel it) or removes its line
#   no job id, no ssh_done -> kill its ssh, found by server and start time (meta_script.sh's ERR trap then removes its
#                      line); if no such ssh is found (it is just ending), wait as above
# the local output dirs of cancelled or killed runs are removed at the end; a run whose scancel was not confirmed keeps it
_cleanup_rest() {
    local _drop=() _t _ts_re='^[0-9]{8}_?[0-9]{6}$' _pending _pids _sshd
    while :; do
        _read_jobs
        _pending=()
        for _i in "${!_job_lines[@]}"; do
            IFS=, read -r _srv _jid _rdh _br _ldir _stime _sshd <<<"${_job_lines[_i]}"
            [[ -z "${_stime}" || "${_handled}" == *" ${_stime} "* ]] && continue
            if [[ -n "${_jid}" ]]; then
                echo "cancel job ${_stime} of ${whichgroup}"
                _cancel_line "${_i}" && _drop+=("${_stime}")
                _handled+="${_stime} "
                continue
            fi
            _pids=""
            [[ "${_sshd}" == "ssh_done" ]] || _pids=$(_run_ssh_pids "${_srv}" "${_stime}")
            if [[ -n "${_pids}" ]]; then
                echo "kill ssh of ${_srv},${_stime} (no job id yet): pid ${_pids//$'\n'/ }"
                kill ${_pids} 2>/dev/null || true
                _drop+=("${_stime}")
                _handled+="${_stime} "
                continue
            fi
            _pending+=("${_srv},${_stime}")
        done
        [[ ${#_pending[@]} -eq 0 ]] && break
        echo "$(date '+%H:%M:%S') waiting for a job id or removal of: ${_pending[*]}"
        sleep 5 &
        wait $! || true
    done

    for _t in "${_drop[@]}"; do
        [[ "${_t}" =~ ${_ts_re} && "${_t}" != "${PKQ_RUN_START_TIME}" ]] || continue
        [[ -d "${_out_dir}/${_t}" ]] || continue
        echo "remove ${_out_dir}/${_t}"
        mv "${_out_dir:?}/${_t}" "${_out_dir:?}/${_t}_failed"
    done
}

# killed by <leader>k in nvim (it sends SIGUSR1): cancel the group's other runs, then exit non-zero
# so the nvim batch does not start the next group. kill <pid>, Ctrl-C, closed terminal just exit, with no cleanup.
_on_signal() {
    trap - USR1
    echo "
--- $(date '+%Y-%m-%d %H:%M:%S') select_running_job.sh of ${whichgroup} stopped by <leader>k, cleaning up"
    _cleanup_rest
    exit 1
}
trap _on_signal USR1

run_server=""
run_job=""
PKQ_RUN_START_TIME=""
_round=0
while [[ -z "${run_job}" ]]; do
    _round=$((_round + 1))
    echo "
--- $(date '+%Y-%m-%d %H:%M:%S') check round ${_round}"
    _read_jobs
    # runs write their line only just before their ssh, so the file stays empty for a while after the group starts:
    # just wait for the first line
    if [[ ${#_job_lines[@]} -eq 0 ]]; then
        echo "no lines in ${jobs_file} yet"
        sleep 15 &
        wait $! || true
        continue
    fi
    for _i in "${!_job_lines[@]}"; do
        IFS=, read -r _srv _jid _rdh _br _ldir _stime _sshd <<<"${_job_lines[_i]}"
        # meta_script.sh fills in the job id, or removes its line on an error or Ctrl-C: reread next round
        if [[ -z "${_jid}" ]]; then
            echo "${_srv} ${_stime}: no job id yet"
            continue
        fi
        echo "check ${_srv},${_jid}"
        # slurm_job_status.sh waits until ssh works: skip an unreachable server this round instead of blocking on it
        if ! _ssh_ok "${_srv}"; then
            echo "ssh to ${_srv} failed, skipping it this round"
            continue
        fi
        _with_timeout 60 bash "${_tools_dir}/slurm_job_status.sh" "ssh -o ConnectTimeout=10 ${_srv}" "${_jid}" once </dev/null && _st=0 || _st=$?
        # 0 running, 1 no longer in queue (finished/failed): monitor this one
        if [[ ${_st} -eq 0 || ${_st} -eq 1 ]]; then
            run_idx=${_i}
            run_server=${_srv}
            run_job=${_jid}
            run_dir_home=${_rdh}
            _git_branch=${_br}
            local_dir=${_ldir}
            PKQ_RUN_START_TIME=${_stime}
            run_status=$([[ ${_st} -eq 0 ]] && echo "RUNNING" || echo "no longer in queue")
            break
        fi
    done
    [[ -n "${run_job}" ]] && break
    # in the background + wait: a signal is handled at once, not only after the sleep ends.
    # the kill hits the whole process group, so sleep dies too and wait returns non-zero: without "|| true", set -e
    # (bash 3.2) exits on that status before the pending USR1 trap runs, and _on_signal never fires
    sleep 15 &
    wait $! || true
done
echo "${run_server},${run_job} is ${run_status}, cancelling the others"
_handled+="${PKQ_RUN_START_TIME} "
_cleanup_rest

nohup_log="${local_dir}/nohup_monitor.log"
echo "

local dir: ${local_dir}"

monitor_args=(${PKQ_MODE} "${run_server}" "${run_job}" "${run_dir_home}" "${_project_name}" "${_git_branch}" "${local_dir}" "${PKQ_RUN_START_TIME}")

echo """nohup bash ${_tools_dir}/remote_monitor.sh ${monitor_args[@]} >> $nohup_log 2>&1 &""" >>$nohup_log

nohup bash "${_tools_dir}/remote_monitor.sh" "${monitor_args[@]}" >>"$nohup_log" 2>&1 &
monitor_pid=$!
echo "Background monitor PID:
ps -ef |grep $monitor_pid"

echo "see logs at
${local_dir}
${PKQ_RUN_START_TIME}

"

echo "${PKQ_RUN_START_TIME}" > /Users/jinma63/project/zzzpkqoutput/${_project_name}/select_running_job/${whichgroup}_done

trap - USR1

# exit 0 tells the nvim batch that this group is cleanly done, so it starts the next group
exit 0
