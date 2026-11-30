export LC_ALL=C

# Keep repeated clicks from opening multiple menus or starting overlapping actions.
exec 9>"${XDG_RUNTIME_DIR:?}/waybar-bluetooth.lock"
flock -n 9 || exit 0

bt() {
  bluetoothctl --timeout 15 "$@"
}

run_action() {
  local result
  if ! result=$(bt "$@" 2>&1); then
    printf '%s\n' "$result" >&2
    notify-send -u critical "Bluetoothの操作に失敗しました" "$result" || true
    return 1
  fi
}

controller=$(bt show 2>/dev/null) || controller=""
if [[ $controller != *"Controller "* ]]; then
  notify-send "Bluetooth" "Bluetoothアダプターが見つかりません。" || true
  exit 0
fi

if [[ $controller == *"Powered: yes"* ]]; then
  power_action=off
  power_label="Bluetoothをオフにする"
else
  power_action=on
  power_label="Bluetoothをオンにする"
fi

labels=()
addresses=()
declare -A seen=()

# Connected devices come first, followed by the other paired devices.
# Keep addresses separate from labels so duplicate device names are safe.
for filter in Connected Paired; do
  while read -r kind address name; do
    [[ $kind == Device && $address =~ ^([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}$ ]] || continue
    [[ -z ${seen[$address]+present} ]] || continue
    seen[$address]=1
    info=$(bt info "$address" 2>/dev/null) || continue
    if [[ $info == *"Connected: yes"* ]]; then
      labels+=("●  $name — 接続中（クリックで切断）")
    else
      labels+=("○  $name — 未接続（クリックで接続）")
    fi
    addresses+=("$address")
  done < <(bt devices "$filter")
done

device_count=${#addresses[@]}
labels+=("$power_label" "新しい機器を登録・Bluetooth設定を開く")

# Return the original row index even after filtering the device list.
selection=$(printf '%s\n' "${labels[@]}" | wofi --dmenu \
  --prompt Bluetooth --location top_right --width 560 --height 360 \
  --xoffset 12 --yoffset 54 --no-custom-entry --cache-file /dev/null \
  --define dmenu-print_line_num=true --define allow_images=false \
  --define allow_markup=false --define single_click=true) || exit 0
[[ $selection =~ ^[0-9]+$ ]] || exit 0

if (( selection < device_count )); then
  address=${addresses[$selection]}
  # Recheck at click time: the device may have connected while the menu was open.
  info=$(bt info "$address")
  if [[ $info == *"Connected: yes"* ]]; then
    run_action disconnect "$address"
  else
    run_action power on
    run_action connect "$address"
  fi
elif (( selection == device_count )); then
  run_action power "$power_action"
elif (( selection == device_count + 1 )); then
  # Release the lock before opening the separate settings window.
  exec 9>&-
  exec blueman-manager
fi
