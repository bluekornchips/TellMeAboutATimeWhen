#!/usr/bin/env bash
#
# Summary card helpers for tell-me-about.sh result output.
# Colors, section separators, and labeled fields only.
#

COLOR_RESET=""
COLOR_BOLD=""
COLOR_COMMIT=""
COLOR_JIRA=""
COLOR_LINEAR=""
COLOR_GITHUB=""
COLOR_PATH=""
COLOR_SEPARATOR=""
COLOR_LABEL=""

# Initializes color globals, always enabled
#
# Returns:
# - 0 always
print_init() {
	COLOR_RESET=$'\033[0m'
	COLOR_BOLD=$'\033[1m'
	COLOR_COMMIT=$'\033[38;5;39m'
	COLOR_JIRA=$'\033[38;5;208m'
	COLOR_LINEAR=$'\033[38;5;63m'
	COLOR_GITHUB=$'\033[38;5;141m'
	COLOR_PATH=$'\033[38;5;244m'
	COLOR_SEPARATOR=$'\033[38;5;240m'
	COLOR_LABEL=$'\033[1;38;5;255m'

	return 0
}

# Prints an ASCII separator line
#
# Side Effects:
# - Writes a separator line to stdout
#
# Returns:
# - 0 always
print_section() {
	local width="${COLUMNS:-80}"

	if ! [[ "${width}" =~ ^[0-9]+$ ]]; then
		width=80
	elif [[ "${width}" -gt 120 ]]; then
		width=120
	elif [[ "${width}" -lt 20 ]]; then
		width=20
	fi

	printf '\n'
	printf '%s' "${COLOR_SEPARATOR}"

	local i
	for ((i = 0; i < width; i++)); do
		printf '-'
	done

	printf '%s\n' "${COLOR_RESET}"

	return 0
}

# Prints a labeled summary field
#
# Inputs:
# - $1: label
# - $2: value
# - $3: role, commit|jira|linear|github|path|default
#
# Side Effects:
# - Writes one labeled field line to stdout
#
# Returns:
# - 0 always
print_field() {
	local label="${1:-}"
	local value="${2:-}"
	local role="${3:-default}"

	[[ -z "${label}" ]] && return 0

	local color="${COLOR_PATH}"
	case "${role}" in
	commit) color="${COLOR_COMMIT}${COLOR_BOLD}" ;;
	jira) color="${COLOR_JIRA}" ;;
	linear) color="${COLOR_LINEAR}" ;;
	github) color="${COLOR_GITHUB}" ;;
	esac

	local padded_label
	padded_label=$(printf '%-8s' "${label}:")
	printf '%s%s%s %s%s%s\n' \
		"${COLOR_LABEL}" "${padded_label}" "${COLOR_RESET}" \
		"${color}" "${value}" "${COLOR_RESET}"

	return 0
}

# Prints additional path values indented under the previous field
#
# Inputs:
# - $@: path values
#
# Side Effects:
# - Writes indented path lines to stdout
#
# Returns:
# - 0 always
print_paths() {
	local path_value
	for path_value in "$@"; do
		if [[ -n "${path_value}" ]]; then
			printf '         %s%s%s\n' "${COLOR_PATH}" "${path_value}" "${COLOR_RESET}"
		fi
	done

	return 0
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	echo "print.sh:: source this file from tell-me-about.sh; do not run it directly" >&2
	exit 1
fi

print_init || true
