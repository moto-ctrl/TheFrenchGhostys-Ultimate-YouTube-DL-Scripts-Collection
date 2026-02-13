#!/bin/bash
#
# TheFrenchGhosty's Ultimate YouTube-DL Scripts Collection: Unified Script
# https://github.com/TheFrenchGhosty/TheFrenchGhostys-Ultimate-YouTube-DL-Scripts-Collection
# https://github.com/TheFrenchGhosty
#
# Version: 1.0.0
#

# Set script options
set -euo pipefail  # Exit on error, undefined vars, and pipe failures

# Define constants
readonly SCRIPT_NAME="$(basename "$0")"
readonly LOG_FILE="output.log"
readonly ARCHIVE_FILE="archive.log"

# Function to display usage information
usage() {
    cat << EOF
Usage: $SCRIPT_NAME [OPTIONS]

This script archives YouTube content using yt-dlp with high-quality settings.

Options:
    -h, --help              Display this help message
    -v, --verbose           Enable verbose output
    -t, --type TYPE         Content type: channels, playlists, unique, listen (default: channels)
    -f, --format FORMAT     Format type: archivist, watch-pc, watch-mobile, audio-only (default: archivist)
    -b, --batch-file FILE   Specify batch file name (default depends on type)
    --datebefore DATE       Download content before this date (YYYYMMDD format)
    --dateafter DATE        Download content after this date (YYYYMMDD format)

Examples:
    $SCRIPT_NAME -t channels
    $SCRIPT_NAME -t playlists -f watch-pc
    $SCRIPT_NAME -t listen --dateafter $(date --date='30 days ago' +%Y%m%d)

EOF
}

# Function to validate dependencies
validate_dependencies() {
    local missing_deps=()
    
    command -v yt-dlp >/dev/null || missing_deps+=("yt-dlp")
    command -v date >/dev/null || missing_deps+=("date")
    
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        echo "Error: Missing required dependencies: ${missing_deps[*]}" >&2
        exit 1
    fi
}

# Function to build the complex format string dynamically
build_format_string() {
    local format_type="${1:-archivist}"
    
    case "$format_type" in
        "watch-mobile")
            # Simplified format for mobile devices
            echo "(bestvideo[vcodec^=avc1][height=1080][fps>30]/bestvideo[vcodec^=avc1][height=1080]/bestvideo[vcodec^=avc1][height=720][fps>30]/bestvideo[vcodec^=avc1][height=720]/bestvideo[vcodec^=avc1][height=480][fps>30]/bestvideo[vcodec^=avc1][height=480]/bestvideo[vcodec^=avc1][height=360][fps>30]/bestvideo[vcodec^=avc1][height=360]/bestvideo[vcodec^=avc1][height=240][fps>30]/bestvideo[vcodec^=avc1][height=240]/bestvideo[vcodec^=avc1][height=144][fps>30]/bestvideo[vcodec^=avc1][height=144]/bestvideo[vcodec^=avc1])+(bestaudio[acodec^=mp4a]/bestaudio)/best"
            ;;
        "audio-only")
            # Audio-only format
            echo "(bestaudio[acodec^=opus]/bestaudio)/best"
            ;;
        *)
            # Default archivist format (and watch-pc format which is similar)
            # Generate the format string programmatically
            local format_parts=()
            
            # Define video specifications: height_fps_priority, height_only_priority
            local heights=(4320 2880 2160 1440 1080 720 480 360 240 144)
            local codecs=("av01" "vp09.02" "vp09.00" "vp9" "avc1")
            
            # Build format string with height and FPS priority
            for height in "${heights[@]}"; do
                # Add FPS priority for higher resolutions
                if (( height >= 240 )); then
                    for codec in "${codecs[@]}"; do
                        format_parts+=("bestvideo[vcodec^=$codec][height>=$height][fps>30]")
                    done
                    format_parts+=("bestvideo[height>=$height][fps>30]")
                fi
                
                # Add height only (no FPS priority)
                for codec in "${codecs[@]}"; do
                    format_parts+=("bestvideo[vcodec^=$codec][height>=$height]")
                done
                format_parts+=("bestvideo[height>=$height]")
            done
            
            # Combine all video options with separator
            local video_formats
            video_formats=$(IFS='/'; echo "${format_parts[*]}")
            
            # Add audio options
            local audio_formats="(bestaudio[acodec^=opus]/bestaudio)/best"
            
            # Combine video and audio
            echo "($video_formats)+$audio_formats"
            ;;
    esac
}

# Function to get default batch file based on content type
get_default_batch_file() {
    local content_type="$1"
    
    case "$content_type" in
        "channels")
            echo "Source - Channels.txt"
            ;;
        "playlists")
            echo "Source - Playlists.txt"
            ;;
        "unique")
            echo "Source - Unique.txt"
            ;;
        "listen")
            echo "Source - Listen.txt"
            ;;
        "watch-mobile")
            echo "Source - Watch on Mobile Devices.txt"
            ;;
        "watch-pc")
            echo "Source - Watch on PC.txt"
            ;;
        *)
            echo "Source - Channels.txt"
            ;;
    esac
}

# Function to get output template based on content type
get_output_template() {
    local content_type="$1"
    local format_type="$2"
    
    case "$content_type" in
        "listen")
            # Audio-only template
            echo "%(uploader)s - %(upload_date)s - %(title)s [%(id)s].%(ext)s"
            ;;
        "playlists")
            # Playlist template
            echo "%(playlist)s - (%(uploader)s)/%(upload_date)s - %(title)s/%(upload_date)s - %(title)s [%(id)s].%(ext)s"
            ;;
        "unique")
            # Unique videos template
            echo "%(title)s - %(uploader)s - %(upload_date)s/%(title)s - %(uploader)s - %(upload_date)s [%(id)s].%(ext)s"
            ;;
        *)
            # Default (channels) template
            if [[ "$format_type" == "watch-pc" ]] || [[ "$format_type" == "watch-mobile" ]]; then
                echo "%(uploader)s - %(upload_date)s - %(title)s [%(id)s].%(ext)s"
            else
                echo "%(uploader)s/%(uploader)s - %(upload_date)s - %(title)s/%(uploader)s - %(upload_date)s - %(title)s [%(id)s].%(ext)s"
            fi
            ;;
    esac
}

# Parse command line arguments
parse_arguments() {
    local content_type="channels"
    local format_type="archivist"
    local batch_file=""
    local verbose_flag=""
    local date_before=""
    local date_after=""
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help)
                usage
                exit 0
                ;;
            -v|--verbose)
                verbose_flag="--verbose"
                shift
                ;;
            -t|--type)
                content_type="$2"
                shift 2
                ;;
            -f|--format)
                format_type="$2"
                shift 2
                ;;
            -b|--batch-file)
                batch_file="$2"
                shift 2
                ;;
            --datebefore)
                date_before="--datebefore $2"
                shift 2
                ;;
            --dateafter)
                date_after="--dateafter $2"
                shift 2
                ;;
            *)
                echo "Unknown option: $1" >&2
                usage
                exit 1
                ;;
        esac
    done
    
    # Set default batch file if not specified
    if [[ -z "$batch_file" ]]; then
        batch_file=$(get_default_batch_file "$content_type")
    fi
    
    # Return values via printf since we can't return arrays from functions in bash
    printf '%s\n' "$content_type" "$format_type" "$batch_file" "$verbose_flag" "$date_before" "$date_after"
}

# Main function to execute the download process
main() {
    # Parse arguments
    local args
    mapfile -t args < <(parse_arguments "$@")
    
    local content_type="${args[0]}"
    local format_type="${args[1]}"
    local batch_file="${args[2]}"
    local verbose_flag="${args[3]}"
    local date_before="${args[4]}"
    local date_after="${args[5]}"
    
    validate_dependencies
    
    # Check if batch file exists
    if [[ ! -f "$batch_file" ]]; then
        echo "Error: Batch file '$batch_file' does not exist." >&2
        exit 1
    fi
    
    # Build format string
    local format_string
    format_string=$(build_format_string "$format_type")
    
    # Get output template
    local output_template
    output_template=$(get_output_template "$content_type" "$format_type")
    
    echo "Starting YouTube content download process..."
    echo "Content type: $content_type"
    echo "Format type: $format_type"
    echo "Batch file: $batch_file"
    echo "Output template: $output_template"
    
    # Determine additional parameters based on content type
    local extra_params=()
    local merge_format="mkv"
    
    case "$content_type" in
        "listen")
            # Audio-only requires different parameters
            extra_params+=(--extract-audio)
            merge_format=""  # No merging needed for audio
            ;;
        *)
            # For video content, preserve original behavior
            extra_params+=(--write-description --write-info-json --write-annotations --write-thumbnail --embed-thumbnail --all-subs --embed-subs --get-comments)
            ;;
    esac
    
    # Add date filters if specified
    if [[ -n "$date_before" ]]; then
        extra_params+=("$date_before")
    elif [[ -n "$date_after" ]]; then
        extra_params+=("$date_after")
    elif [[ "$content_type" != "listen" ]]; then
        # Apply default date filter for non-listen types if not overridden
        if [[ "$content_type" == "unique" ]]; then
            extra_params+=(--dateafter "$(date --date='30 days ago' +%Y%m%d)")
        else
            extra_params+=(--datebefore "$(date --date='30 days ago' +%Y%m%d)")
        fi
    fi
    
    # Execute yt-dlp with all parameters
    yt-dlp \
        --format "$format_string" \
        $verbose_flag \
        --force-ipv4 \
        --sleep-requests 1 \
        --sleep-interval 5 \
        --max-sleep-interval 30 \
        --ignore-errors \
        --no-continue \
        --no-overwrites \
        --download-archive "$ARCHIVE_FILE" \
        --add-metadata \
        --parse-metadata "%(title)s:%(meta_title)s" \
        --parse-metadata "%(uploader)s:%(meta_artist)s" \
        --check-formats \
        --concurrent-fragments 3 \
        --match-filter "!is_live & !live" \
        --output "$output_template" \
        ${merge_format:+--merge-output-format "$merge_format"} \
        --throttled-rate 100K \
        --batch-file "$batch_file" \
        "${extra_params[@]}" \
        2>&1 | tee "$LOG_FILE"
    
    local exit_code=${PIPESTATUS[0]}
    
    if [[ $exit_code -eq 0 ]]; then
        echo "Download process completed successfully. Check $LOG_FILE for details."
    else
        echo "Download process completed with errors. Check $LOG_FILE for details."
        exit $exit_code
    fi
}

# Run main function with all arguments
main "$@"