#!/usr/bin/env bash
set -euo pipefail

# Tofi Light Picker - Control Home Assistant lights via tofi menu

show_error() {
    local msg="$1"
    if command -v notify-send &>/dev/null; then
				title=$(echo $msg | jq -r '.error')
  			message=$(echo $msg | jq -r '.message')
        notify-send -u critical "Light Picker - $title" "$message"
    fi
    echo "Error: $msg" >&2
    exit 1
}

show_result() {
    local msg="$1"
    if command -v notify-send &>/dev/null; then
				title=$(echo $msg | jq -r '.entity_id')
  			message=$(echo $msg | jq -r '.action')
        notify-send -u low "Light Picker - $title" "$message"
    fi
    echo "Info: $msg" >&2
    exit 1
}

# Check dependencies
for cmd in tofi jq light; do
    if ! command -v "$cmd" &>/dev/null; then
        show_error "Missing dependency: $cmd"
    fi
done

# Menu helper - returns empty string if user cancels
menu() {
    local prompt="$1"
    tofi --prompt-text "$prompt " || true
}

# Text input helper
input() {
    local prompt="$1"
    tofi --prompt-text "$prompt " --require-match=false || true
}

# Get rooms
get_rooms() {
    light --rooms 2>/dev/null
}

# Get rooms
get_scenes_for_room() {
    local room_id="$1"
		light --scenes "$room_id" 2>/dev/null
}

# Get lights in a room
get_room_lights() {
    local room_id="$1"
    light --rooms 2>/dev/null | jq -r --arg id "$room_id" 'select(.id == $id) | .lights[]'
}

get_light_id() {
    local light_name="$1"
    light --rooms 2>/dev/null | jq -r --arg name "$light_name" 'select(.name == $name) | .id'
}

# Get light friendly name from id
get_light_name() {
    local light_id="$1"
    light --lights 2>/dev/null | jq -r --arg id "$light_id" 'select(.id == $id) | .name'
}

# Get room id from room name
get_scene_id() {
    local scene_name="$1"
		local scenes="$2"
		echo "$scenes" | jq -r --arg name "$scene_name" 'select(.name == $name) | .id'
}

# Get room id from room name
get_room_id() {
    local room_name="$1"
		local rooms="$2"
    echo "$rooms" | jq -r --arg name "$room_name" 'select(.name == $name) | .id'
}

# Screen 1: Select room
rooms=$(get_rooms)
room=$(echo $rooms | jq -r '.name' | menu "Room:")
[[ -z "$room" ]] && exit 0

room_id=$(get_room_id "$room" "$rooms")
#echo $room_id
# Screen 2: Select target (whole room or individual light)
room_lights=$(get_room_lights "$room_id")

target_options="→ All lights in $room"$'\n'"$room_lights"
target=$(echo -e "$target_options" | sed '/^$/d' | menu "Light:")
[[ -z "$target" ]] && exit 0

# Determine actual target name for light CLI and create actions list
if [[ "$target" == "→ All lights in $room" ]]; then
		target_id=$(get_room_id "$room" "$rooms")
		echo "$target_id"
		actions="Turn On
Turn Off
Toggle
Set Brightness
Set Color
Set Scene"	
		target_type="Room"
else
    target_id=$(get_light_id "$target")
		actions="Turn On
Turn Off
Toggle Set
Brightness
Set Color"
		target_type="Light"
fi

# Screen 3: Select action
action=$(echo "$actions" | menu "Action:")
[[ -z "$action" ]] && exit 0

echo "$action"

# Execute action
case "$action" in
    "Turn On")
				result=$(light --on "$target_type" "$target_id")
				show_result "$result"
        ;;
    "Turn Off")
				result=$(light --off "$target_type" "$target_id")
				show_result "$result"
        ;;
    "Toggle")
				result=$(light --toggle "$target_type" "$target_id")
				show_result "$result"
        ;;
		"Set Scene")
				echo "$target_id"
				scenes=$(get_scenes_for_room "$target_id")
				echo "$scenes"

				target_scene=$(echo "$scenes" | jq -r '.name' | menu "Scenes:")
				[[ -z "$target_scene" ]] && exit 0

				scene_id=$(get_scene_id "$target_scene" "$scenes")
				
				result=$(light --set-scene "$target_id" "$scene_id")
				show_result "$result"
        ;;		
    "Set Brightness")
        brightness=$(echo "" | input "Brightness (0-100):")
        [[ -z "$brightness" ]] && exit 0
        if ! [[ "$brightness" =~ ^[0-9]+$ ]] || (( brightness < 0 || brightness > 100 )); then
            show_error "Brightness must be a number between 0 and 100"
        fi
				result=$(light --brightness "$target_id" "$brightness")
				show_result "$result"
        ;;
    "Set Color")
        color_presets="Warm White (2700K)
					Cool White (4000K)
					Daylight (5500K)
					Red
					Green
					Blue
					Custom..."

        color_choice=$(echo "$color_presets" | menu "Color:")
        [[ -z "$color_choice" ]] && exit 0

        case "$color_choice" in
            "Warm White (2700K)")
                color_value="2700K"
                ;;
            "Cool White (4000K)")
                color_value="4000K"
                ;;
            "Daylight (5500K)")
                color_value="5500K"
                ;;
            "Red")
                color_value="#ff0000"
                ;;
            "Green")
                color_value="#00ff00"
                ;;
            "Blue")
                color_value="#0000ff"
                ;;
            "Custom...")
                color_value=$(input "Color (hex #rrggbb or kelvin):")
                [[ -z "$color_value" ]] && exit 0
                ;;
            *)
                show_error "Unknown color selection"
                ;;
        esac
				result=$(light --color "$target_id" "$color_value")
				show_result "$result"
        ;;
    *)
        show_error "Unknown action: $action"
        ;;
esac
