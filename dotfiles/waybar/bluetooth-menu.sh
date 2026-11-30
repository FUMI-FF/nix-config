export LC_ALL=C

# Serialize clicks until the popup PID has been published.
pid_file="${XDG_RUNTIME_DIR:?}/waybar-bluetooth.pid"
exec 8>"$XDG_RUNTIME_DIR/waybar-bluetooth-toggle.lock"
flock 8
exec 9>"$XDG_RUNTIME_DIR/waybar-bluetooth.lock"
if ! flock -n 9; then
  if read -r popup < "$pid_file" && [[ $popup =~ ^[0-9]+$ ]]; then
    kill -TERM "$popup" 2>/dev/null || true
  fi
  exit 0
fi

popup_pid=""
cleanup() {
  if [[ -n $popup_pid ]]; then
    kill "$popup_pid" 2>/dev/null || true
    wait "$popup_pid" 2>/dev/null || true
  fi
  rm -f "$pid_file"
}
trap cleanup EXIT
trap 'exit 0' INT TERM

# Anchor below the clicked icon on its monitor. Waybar already reserves the
# top 44px, so only a small gap is needed instead of adding its height again.
position=(--location top_right --xoffset -12)
width=640
cursor=$(hyprctl cursorpos 2>/dev/null) || cursor=""
if [[ $cursor =~ ^([0-9-]+),[[:space:]]*([0-9-]+)$ ]]; then
  cursor_x=${BASH_REMATCH[1]}
  cursor_y=${BASH_REMATCH[2]}
  geometry=$(hyprctl layers -j 2>/dev/null | jq -r \
    --argjson x "$cursor_x" --argjson y "$cursor_y" '
    to_entries[] | .key as $monitor | .value.levels["2"][] |
    select(.namespace == "waybar" and $x >= .x and $x < .x + .w
      and $y >= .y - 10 and $y <= .y + .h + 10) |
    [$monitor, .x, .w, .y, .h] | @tsv' ) || geometry=""
  if [[ -n $geometry ]]; then
    IFS=$'\t' read -r monitor bar_x bar_width bar_y bar_height <<< "$geometry"
    # Waybar has a 12px margin on each side.
    monitor_width=$((bar_width + 24))
    (( width > monitor_width - 24 )) && width=$((monitor_width - 24))
    left=$((cursor_x - bar_x + 12 - width / 2))
    (( left < 12 )) && left=12
    (( left > monitor_width - width - 12 )) && left=$((monitor_width - width - 12))
    position=(--monitor "$monitor" --location top_left --xoffset "$left"
      --global-top "$((bar_y + bar_height + 4))")
  fi
fi

bt() {
  # bluetoothctl's --timeout keeps it alive for the full interval even after
  # these queries finish. Bound hung queries without delaying successful ones.
  timeout 3 bluetoothctl "$@"
}

controller=$(bt show 2>/dev/null) || controller=""
labels=()
declare -A seen=()

if [[ $controller != *"Controller "* ]]; then
  labels+=("Bluetoothアダプターが見つかりません")
elif [[ $controller != *"Powered: yes"* ]]; then
  labels+=("Bluetoothはオフです")
else
  # Query each list once instead of requesting info for every device.
  # Connected devices come first; paired devices fill in the disconnected rows.
  for filter in Connected Paired; do
    while read -r kind address name; do
      [[ $kind == Device && $address =~ ^([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}$ ]] || continue
      [[ -z ${seen[$address]+present} ]] || continue
      seen[$address]=1
      if [[ $filter == Connected ]]; then
        labels+=("●  $name — 接続中")
      else
        labels+=("○  $name — 未接続")
      fi
    done < <(bt devices "$filter" 2>/dev/null)
  done
  if (( ${#labels[@]} == 0 )); then
    labels+=("接続中・登録済みの機器はありません")
  fi
fi

# The transparent backdrop receives outside clicks, including the Waybar button,
# so the click dismisses the popup without also launching a second instance.
python3 "$BLUETOOTH_MENU_UI" --style "$BLUETOOTH_MENU_STYLE" \
  "${position[@]}" --width "$width" --yoffset 48 \
  8>&- 9>&- > /dev/null <<< "$(printf '%s\n' "${labels[@]}")" &
popup_pid=$!
printf '%s\n' "$popup_pid" > "$pid_file"
flock -u 8
exec 8>&-
wait "$popup_pid" || true
popup_pid=""
