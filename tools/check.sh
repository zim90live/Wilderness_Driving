#!/bin/bash
# Refuse silent timeouts and parse/runtime errors, even when Godot exits with 0.
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
if [ ! -x "$engine" ]; then engine="$(command -v godot || true)"; fi
if [ -z "$engine" ]; then
    echo "请用 GODOT 环境变量指定 Godot 4.8 的可执行文件路径。" >&2
    exit 2
fi
mkdir -p build
touch build/.gdignore
out="$(mktemp -d "$PWD/build/qa-XXXXXXXX")"
echo "日志位于 $out"
if [ ! -f .godot/uid_cache.bin ]; then
    "$engine" --headless --log-file "$out/import.log" --import > "$out/import.txt" 2>&1
fi
failed=0
run_suite() {
    local name="$1" script="$2" end="$3" log="$out/$1.txt"
    shift 3
    local clock=(--fixed-fps 30)
    # Audio captures need the real asynchronous audio clock.
    if [ "$name" = soundstage ]; then clock=(--audio-driver Dummy); fi
    printf '%-13s ' "$name"
    if "$engine" --headless --log-file "$out/$name-parse.log" --check-only --script "tests/$script.gd" > "$log" 2>&1 \
        && ! grep -Eq 'SCRIPT ERROR|Parse Error|Failed to load script' "$log" \
        && "$engine" --headless --log-file "$out/$name.log" "${clock[@]}" --quit-after 32000 --script "tests/$script.gd" "$@" > "$log" 2>&1 \
        && grep -Eq "$end" "$log" \
        && ! grep -Eq 'FAIL|SCRIPT ERROR|Parse Error|Invalid call|ObjectDB instances leaked' "$log" \
        && ! grep -E 'ERROR:' "$log" | grep -Fv 'Condition "ret != noErr" is true.'; then
        grep -E "$end" "$log"
    else
        echo 'FAIL'
        tail -n 16 "$log"
        failed=1
    fi
}
run_suite bench bench '^[0-9]+ cases .* 0 failed$'
run_suite contact contact '^contact [0-9]+ cases, 0 failed$'
run_suite shoulder shoulder '^shoulder [0-9]+ cases, 0 failed$'
run_suite curb curb '^curb [0-9]+ cases, 0 failed$'
run_suite wall wall '^wall [0-9]+ cases, 0 failed$'
run_suite barrier wall '^wall [0-9]+ cases, 0 failed$' -- .45
run_suite envelope envelope '^envelope [0-9]+ cases, 0 failed$'
run_suite links links '^links [0-9]+ cases, 0 failed$'
run_suite settle settle '^settle [0-9]+ cases, 0 failed$'
run_suite gear_view gear_view '^gear_view [0-9]+ cases, 0 failed$'
run_suite well well '^well [0-9]+ cases, 0 failed \([0-9]+ probes\)$'
run_suite axle axle '^axle [0-9]+ cases, 0 failed$'
run_suite breakover breakover '^breakover [0-9]+ cases, 0 failed$'
run_suite rock_lane rock_lane '^rock_lane [0-9]+ cases, 0 failed$'
run_suite tangent tangent '^tangent failures 0$'
run_suite road road '^road [0-9]+ cases, 0 failed$'
run_suite transient transient '^transient [0-9]+ cases, 0 failed$'
run_suite release release '^release [0-9]+ cases, 0 failed$'
run_suite handling handling '^handling [0-9]+ cases, 0 failed$'
run_suite technical technical '^technical [0-9]+ cases, 0 failed$'
run_suite pace pace '^pace [0-9]+ cases, 0 failed$'
run_suite step_profiles step_profiles '^step_profiles [0-9]+ cases, 0 failed$'
run_suite stairs stairs '^stairs [0-9]+ cases, 0 failed$'
run_suite changeover changeover '^changeover [0-9]+ cases, 0 failed$'
run_suite drivability drivability '^drivability [0-9]+ cases, 0 failed$'
run_suite soil soil '^soil failures 0$'
run_suite ford ford '^ford failures 0$'
run_suite range range '^range [0-9]+ cases, 0 failed$'
run_suite session session '^failures 0$'
run_suite startup startup '^startup [0-9]+ cases, 0 failed$'
run_suite gamepad gamepad '^gamepad [0-9]+ cases, 0 failed$'
run_suite inputs inputs '^inputs [0-9]+ cases, 0 failed$'
run_suite pointer pointer '^pointer [0-9]+ cases, 0 failed$'
run_suite torsion torsion '^torsion [0-9]+ cases, 0 failed$'
run_suite tip_in tip_in '^tip_in [0-9]+ cases, 0 failed$'
run_suite shaft_view shaft_view '^shaft_view [0-9]+ cases, 0 failed$'
run_suite turning turning '^turning [0-9]+ cases, 0 failed$'
run_suite sight sight '^sight [0-9]+ cases, 0 failed$'
run_suite skid_view skid_view '^skid_view [0-9]+ cases, 0 failed$'
run_suite steering steering '^steering [0-9]+ cases, 0 failed$'
run_suite rumble rumble '^rumble [0-9]+ cases, 0 failed$'
run_suite formation formation '^formation [0-9]+ cases, 0 failed$'
run_suite sightline sightline '^sightline [0-9]+ cases, 0 failed$'
run_suite gates gates '^gates [0-9]+ cases, 0 failed$'
run_suite charts charts '^charts failures 0$'
run_suite replay replay '^replay failures 0$'
run_suite pilot pilot '^pilot [0-9]+ cases, 0 failed$'
run_suite gaze gaze '^gaze [0-9]+ cases, 0 failed$'
run_suite cabin cabin '^cabin [0-9]+ cases, 0 failed$'
run_suite lens lens '^lens [0-9]+ cases, 0 failed$'
run_suite plate_work plate_work '^plate_work [0-9]+ cases, 0 failed$'
run_suite clutch clutch '^clutch [0-9]+ cases, 0 failed$'
run_suite shift shift '^shift [0-9]+ cases, 0 failed$'
run_suite brakes brakes '^brakes [0-9]+ cases, 0 failed$'
run_suite brake_response brake_response '^brake_response [0-9]+ cases, 0 failed$'
run_suite temperatures temperatures '^temperatures [0-9]+ cases, 0 failed$'
run_suite tyre_response tyre_response '^tyre_response [0-9]+ cases, 0 failed$'
run_suite tyre_view tyre_view '^tyre_view [0-9]+ cases, 0 failed$'
run_suite heat_view heat_view '^heat_view [0-9]+ cases, 0 failed$'
run_suite soundstage soundstage '^soundstage failures 0$'
run_suite trail trail '^TRAIL PASS '
run_suite keyboard trail '^TRAIL PASS ' -- keys
run_suite rain trail '^TRAIL PASS ' -- keys rain
run_suite pointer_lap trail '^TRAIL PASS ' -- pointer feedback
run_suite feedback_lap trail '^TRAIL PASS ' -- keys feedback
run_suite direct_lap trail '^TRAIL PASS ' -- direct rain
if [ "$failed" -ne 0 ]; then exit 1; fi
echo '全部回归测试通过'
