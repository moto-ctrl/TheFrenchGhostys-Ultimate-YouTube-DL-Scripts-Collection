#!/bin/bash
#
# TheFrenchGhosty's Ultimate YouTube-DL Scripts Collection: The ultimate collection of scripts for YouTube-DL
# https://github.com/TheFrenchGhosty/TheFrenchGhostys-Ultimate-YouTube-DL-Scripts-Collection
# https://github.com/TheFrenchGhosty
#
# Version: 3.4.0 (Refactored)
#

# Set script options
set -euo pipefail  # Exit on error, undefined vars, and pipe failures

# Define constants
readonly SCRIPT_NAME="$(basename "$0")"
readonly LOG_FILE="output.log"
readonly ARCHIVE_FILE="archive.log"
readonly BATCH_FILE="Source - Listen.txt"

# Function to display usage information
usage() {
    cat << EOF
Usage: $SCRIPT_NAME [OPTIONS]

This script downloads audio-only content from YouTube using yt-dlp with high-quality settings.

Options:
    -h, --help      Display this help message
    -v, --verbose   Enable verbose output

EOF
}

# Function to validate dependencies
validate_dependencies() {
    local missing_deps=()
    
    command -v yt-dlp >/dev/null || missing_deps+=("yt-dlp")
    
    if [[ ${#missing_deps[@]} -gt 0 ]]; then
        echo "Error: Missing required dependencies: ${missing_deps[*]}" >&2
        exit 1
    fi
}

# Function to parse command line arguments
parse_arguments() {
    local verbose_flag=""
    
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
            *)
                echo "Unknown option: $1" >&2
                usage
                exit 1
                ;;
        esac
    done
    
    echo "$verbose_flag"
}

# Main function to execute the download process
main() {
    local verbose_flag
    verbose_flag=$(parse_arguments "$@")
    
    validate_dependencies
    
    # Check if batch file exists
    if [[ ! -f "$BATCH_FILE" ]]; then
        echo "Error: Batch file '$BATCH_FILE' does not exist." >&2
        exit 1
    fi
    
    echo "Starting YouTube audio download process..."
    echo "Using format: Best quality audio (OPUS preferred)"
    
    # Execute yt-dlp with all parameters
    yt-dlp \
        --format "(bestaudio[acodec^=opus]/bestaudio)/best" \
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
        --extract-audio \
        --check-formats \
        --concurrent-fragments 3 \
        --output "%(uploader)s - %(upload_date)s - %(title)s [%(id)s].%(ext)s" \
        --throttled-rate 100K \
        --batch-file "$BATCH_FILE" \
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
