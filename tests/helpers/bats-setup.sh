#!/usr/bin/env bash
#
# Shared Bats bootstrap for tool and orchestrator suites.
#

# Resolves repo root and common paths for a relative script
#
# Inputs:
# - $1: script path relative to GIT_ROOT, e.g. tools/github.sh
#
# Side Effects:
# - Sets and exports GIT_ROOT, SCRIPT, HELPER
#
# Returns:
# - 0 on success
# - 1 on failure
bats_resolve_paths() {
	local script_rel="${1:-}"

	if [[ -z "${script_rel}" ]]; then
		echo "bats_resolve_paths:: script relative path is required" >&2
		return 1
	fi

	GIT_ROOT="$(git rev-parse --show-toplevel || echo "")"
	if [[ -z "${GIT_ROOT}" ]]; then
		echo "bats_resolve_paths:: Failed to get git root" >&2
		return 1
	fi

	SCRIPT="${GIT_ROOT}/${script_rel}"
	HELPER="${GIT_ROOT}/tests/helpers/repo.sh"

	if [[ ! -f "${SCRIPT}" ]]; then
		echo "bats_resolve_paths:: Script not found: ${SCRIPT}" >&2
		return 1
	fi

	export GIT_ROOT
	export SCRIPT
	export HELPER

	return 0
}

# Sources shared libs and an optional tool script
#
# Inputs:
# - $1: optional tool script path
#
# Side Effects:
# - Sources print, util, git, tickets, config, and commits libs
# - Optionally sources the tool script
#
# Returns:
# - 0 on success
# - 1 on failure
bats_source_libs() {
	local tool_script="${1:-}"

	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tools/lib/print.sh" || return 1
	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tools/lib/util.sh" || return 1
	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tools/lib/git.sh" || return 1
	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tools/lib/tickets.sh" || return 1
	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tools/lib/config.sh" || return 1
	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tools/lib/commits.sh" || return 1

	if [[ -n "${tool_script}" ]]; then
		# shellcheck disable=SC1090
		source "${tool_script}" || return 1
	fi

	return 0
}

# Asserts a sourced-only tool rejects direct execution
#
# Inputs:
# - $1: script path
#
# Returns:
# - 0 on success
# - 1 on failure
assert_rejects_direct_execution() {
	local script_path="${1:-}"

	if [[ -z "${script_path}" ]]; then
		echo "assert_rejects_direct_execution:: script_path is required" >&2
		return 1
	fi

	local status=0
	local output
	output=$("${script_path}" 2>&1) && status=0 || status=$?
	if [[ "${status}" -ne 1 ]]; then
		echo "assert_rejects_direct_execution:: expected exit 1, got ${status}" >&2
		return 1
	fi

	if ! echo "${output}" | grep -q "do not run it directly"; then
		echo "assert_rejects_direct_execution:: missing direct-run message" >&2
		return 1
	fi

	return 0
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	echo "bats-setup.sh:: source this file from Bats tests; do not run it directly" >&2
	exit 1
fi
