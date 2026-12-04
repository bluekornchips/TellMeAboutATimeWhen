#!/usr/bin/env bash
#
# Jira helpers for tell-me-about.sh. Sourced by the orchestrator, not run directly.
#

# Validates Atlassian CLI authentication
#
# Returns:
# - 0 on success
# - 1 on failure
validate_jira_auth() {
	if ! acli jira auth status >/dev/null 2>&1; then
		cat <<EOF >&2
validate_jira_auth:: Atlassian CLI is not authenticated
validate_jira_auth:: Run one of the following commands to login
validate_jira_auth:: acli jira auth login --web
validate_jira_auth:: acli jira auth login --site <site> --email <email> --token
EOF
		return 1
	fi

	return 0
}

# Runs Jira dependency and authentication checks
#
# Returns:
# - 0 on success
# - 1 on failure
check_jira() {
	require_cmd acli check_jira || return 1
	validate_jira_auth || return 1

	return 0
}

# Gets ticket details for a specific ticket ID
#
# Inputs:
# - $1: ticket_id, JIRA ticket ID
#
# Outputs:
# - Ticket details and comments to stdout when both reads succeed
#
# Returns:
# - 0 on success
# - 1 when ticket_id is missing or the comment list fails
# - 2 when the ticket is not found
get_ticket_details_for_id() {
	local ticket_id="$1"

	if [[ -z "${ticket_id}" ]]; then
		echo "get_ticket_details_for_id:: ticket_id is not set" >&2
		return 1
	fi

	local ticket_output
	ticket_output=$(acli jira workitem view "${ticket_id}" 2>/dev/null) || return 2

	local comments_output
	if ! comments_output=$(acli jira workitem comment list --key "${ticket_id}" 2>/dev/null); then
		echo "get_ticket_details_for_id:: Failed to retrieve comments for: ${ticket_id}" >&2
		return 1
	fi

	echo "${ticket_output}"
	if [[ -n "${comments_output}" ]]; then
		echo "${comments_output}"
	fi

	return 0
}

# Writes Jira ticket details for IDs found in a commit message
#
# Inputs:
# - $1: commit hash
# - $2: output file
#
# Returns:
# - 0 on success
# - 1 on failure
write_jira_details() {
	write_ticket_details "${1:-}" "${2:-}" get_ticket_details_for_id || return $?

	return 0
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	echo "jira.sh:: source this file from tell-me-about.sh; do not run it directly" >&2
	exit 1
fi
