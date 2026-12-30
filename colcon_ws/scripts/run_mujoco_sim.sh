#!/bin/bash

# MuJoCo simulator launcher: starts mujoco_sim_node (mujoco_ros2_sim) and waits until it
# answers its services.
#
# Usage:
#   run_mujoco_sim.sh [--gui] [--paused] [--world FILE] [--realtime-factor X] [-- ROS ARGS...]
#
#   --gui                 open the window (the extension of mujoco_ros2_sim_gui)
#   --paused              wait for start_sim.sh before the time goes (without it the
#                         simulation plays from the start)
#   --world FILE          a MuJoCo world file (default: the flat floor of mujoco_ros2_sim_core)
#   --realtime-factor X   simulated seconds per second (default 1.0)
#   -- ROS ARGS           given to the node after --ros-args (e.g. -- -p extensions:="['sensors']")
#
# It prints "mujoco_sim ready" when the node answers its services: wait for that line before
# spawning a robot.
#
# Stop it with Ctrl+C, or with SIGINT / SIGTERM sent to this script. It also stops when the
# node exits (the quit of /set_simulation_state, a crash).

usage() { sed -n '3,16p' "$0" | sed 's/^# \?//'; }

# Started in the background (`&`, nohup), a script inherits SIGINT as ignored, and bash
# cannot trap a signal that was ignored when it started: `kill -INT` on this script then
# did nothing at all. Start again with SIGINT back at its default.
if [ -z "${RUN_SIMULATOR_SIGINT_RESET:-}" ]; then
    sigign="$(awk '/^SigIgn:/ {print $2}' "/proc/$$/status" 2>/dev/null)"
    if [ -n "$sigign" ] && [ $(( 0x$sigign & 0x2 )) -ne 0 ] && env --default-signal=INT true 2>/dev/null; then
        export RUN_SIMULATOR_SIGINT_RESET=1
        exec env --default-signal=INT "$0" "$@"
    fi
fi

script_dir="$(cd "$(dirname "$0")" && pwd)"
ws_dir="$(cd "${script_dir}/.." && pwd)"

GUI=false
PAUSED=false
WORLD=""
REALTIME_FACTOR="1.0"
EXTRA=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        --gui) GUI=true ;;
        --paused) PAUSED=true ;;
        --world) WORLD="$2"; shift ;;
        --realtime-factor) REALTIME_FACTOR="$2"; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; EXTRA=("$@"); break ;;
        *) echo "Error: unknown argument '$1'" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

# The node's environment, unless the caller has it already.
if ! command -v ros2 >/dev/null 2>&1; then
    if [ -f /opt/ros/${ROS_DISTRO:-humble}/setup.bash ]; then
        # shellcheck disable=SC1091
        source /opt/ros/${ROS_DISTRO:-humble}/setup.bash
    else
        echo "Error: ROS 2 is not set up (/opt/ros/${ROS_DISTRO:-humble}/setup.bash not found)." >&2
        exit 1
    fi
fi
if [ -f "${ws_dir}/install/setup.bash" ]; then
    # shellcheck disable=SC1091
    source "${ws_dir}/install/setup.bash" 2>/dev/null
fi
NODE_BIN="$(ros2 pkg prefix mujoco_ros2_sim_core 2>/dev/null)/lib/mujoco_ros2_sim_core/mujoco_sim_node"
if [ ! -x "$NODE_BIN" ]; then
    echo "Error: mujoco_ros2_sim is not built." >&2
    echo "  cd ${ws_dir} && source /opt/ros/${ROS_DISTRO:-humble}/setup.bash && colcon build --packages-up-to mujoco_ros2_sim" >&2
    exit 1
fi
if [ -z "$WORLD" ]; then
    WORLD="$(ros2 pkg prefix mujoco_ros2_sim_core)/share/mujoco_ros2_sim_core/worlds/flat.xml"
fi
if [ ! -f "$WORLD" ]; then
    echo "Error: world file not found: $WORLD" >&2
    exit 1
fi

# One simulator at a time on a ROS domain: two would answer the same services and publish
# the same topics (/clock among them).
others=""
for pid in $(pgrep -x mujoco_sim_node 2>/dev/null); do
    domain="$(tr '\0' '\n' < "/proc/${pid}/environ" 2>/dev/null | sed -n 's/^ROS_DOMAIN_ID=//p')"
    [ "${domain:-0}" = "${ROS_DOMAIN_ID:-0}" ] && others="$others $pid"
done
if [ -n "$others" ]; then
    echo "Error: a mujoco_sim_node is already running on ROS domain ${ROS_DOMAIN_ID:-0} (PID:$others)." >&2
    echo "  Use it, or stop it with: kill -INT$others" >&2
    exit 1
fi

NODE_PID=""
CLEANING_UP=0
cleanup() {
    [ "$CLEANING_UP" = 0 ] || return 0
    CLEANING_UP=1
    trap '' INT TERM    # a second Ctrl+C must not cut the cleanup short
    echo ""
    if [ -n "$NODE_PID" ] && kill -0 "$NODE_PID" 2>/dev/null; then
        echo "Stopping mujoco_sim_node (PID: $NODE_PID)..."
        kill -INT "$NODE_PID" 2>/dev/null
        waited=0
        while kill -0 "$NODE_PID" 2>/dev/null && [ "$waited" -lt 100 ]; do
            sleep 0.1
            waited=$((waited + 1))
        done
        if kill -0 "$NODE_PID" 2>/dev/null; then
            echo "mujoco_sim_node did not stop within 10 s: killing"
            kill -KILL "$NODE_PID" 2>/dev/null
        fi
        wait "$NODE_PID" 2>/dev/null
    fi
    echo "Cleanup complete."
    exit "${1:-0}"
}
trap 'cleanup 0' INT TERM

echo "Starting mujoco_sim_node (world: $WORLD, gui: $GUI, paused: $PAUSED)..."
"$NODE_BIN" --ros-args -p "world:=$WORLD" -p "start_paused:=$PAUSED" -p "realtime_factor:=$REALTIME_FACTOR" \
    -p "gui:=$GUI" "${EXTRA[@]}" &
NODE_PID=$!
echo "mujoco_sim_node started (PID: $NODE_PID)"

# Ready when the node answers: before that a spawn finds no one.
ready=0
for _ in $(seq 150); do
    kill -0 "$NODE_PID" 2>/dev/null || break
    if ros2 service list 2>/dev/null | grep -qx '/spawn_entity'; then
        ready=1
        break
    fi
    sleep 0.2
done
if [ "$ready" = 1 ]; then
    echo "mujoco_sim ready (PID: $NODE_PID). Press Ctrl+C to stop."
elif kill -0 "$NODE_PID" 2>/dev/null; then
    echo "Warning: the node runs but /spawn_entity did not show up within 30 s (ROS discovery?)." >&2
fi

wait "$NODE_PID"
EXIT_CODE=$?
NODE_PID=""
echo ""
echo "mujoco_sim_node has exited (exit code: $EXIT_CODE)"
cleanup "$EXIT_CODE"
