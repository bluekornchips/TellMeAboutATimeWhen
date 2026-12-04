#!/usr/bin/env bats
#
# Test suite for tools/jira.sh
#

# Resolve script paths for the suite
#
# Side Effects:
# - Exports GIT_ROOT, SCRIPT, and HELPER
#
# Returns:
# - 0 on success
setup_file() {
	# shellcheck disable=SC1090
	source "$(git rev-parse --show-toplevel)/tests/helpers/bats-setup.sh"
	bats_resolve_paths "tools/jira.sh" || return 1

	return 0
}

# Source libs and export REPO_PATH
#
# Side Effects:
# - Sources shared libs and SCRIPT
# - Exports REPO_PATH
#
# Returns:
# - 0 on success
setup() {
	TEST_DIR="${BATS_TEST_TMPDIR:-$(mktemp -d)}"
	export TEST_DIR
	cd "${GIT_ROOT}" || return 1
	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tests/helpers/bats-setup.sh"
	bats_source_libs "${SCRIPT}"
	export REPO_PATH

	return 0
}

# Installs an acli stub that returns ticket and comment details
#
# Side Effects:
# - Defines acli in the current shell
#
# Returns:
# - 0 always
# shellcheck disable=SC2329
mock_acli_success() {
	acli() {
		if [[ "$1" == "jira" && "$2" == "workitem" && "$3" == "view" ]]; then
			local ticket_id="$4"
			echo "Ticket: ${ticket_id}"
			echo "Summary: Test Ticket"
			echo "Status: In Progress"
			echo "Assignee: Test User"
		elif [[ "$1" == "jira" && "$2" == "workitem" && "$3" == "comment" && "$4" == "list" && "$5" == "--key" ]]; then
			echo "Comment 1 by User A on 2025-01-20"
			echo "Comment 2 by User B on 2025-01-21"
		elif [[ "$1" == "jira" && "$2" == "auth" && "$3" == "status" ]]; then
			echo "Authenticated as test@example.com"
		else
			return 1
		fi

		return 0
	}

	return 0
}

# Installs an acli stub that fails auth status
#
# Side Effects:
# - Defines acli in the current shell
#
# Returns:
# - 0 always
# shellcheck disable=SC2329
mock_acli_auth_failure() {
	acli() {
		[[ "$1" == "jira" ]] && return 1

		return 0
	}

	return 0
}

# Installs an acli stub that fails workitem view
#
# Side Effects:
# - Defines acli in the current shell
#
# Returns:
# - 0 always
# shellcheck disable=SC2329
mock_acli_view_failure() {
	acli() {
		if [[ "$1" == "jira" && "$2" == "auth" && "$3" == "status" ]]; then
			echo "Authenticated as test@example.com"
		elif [[ "$1" == "jira" && "$2" == "workitem" && "$3" == "view" ]]; then
			return 1
		else
			return 1
		fi

		return 0
	}

	return 0
}

# Installs an acli stub that fails comment list after a successful view
#
# Side Effects:
# - Defines acli in the current shell
#
# Returns:
# - 0 always
# shellcheck disable=SC2329
mock_acli_comment_failure() {
	acli() {
		if [[ "$1" == "jira" && "$2" == "auth" && "$3" == "status" ]]; then
			echo "Authenticated as test@example.com"
		elif [[ "$1" == "jira" && "$2" == "workitem" && "$3" == "view" ]]; then
			local ticket_id="$4"
			echo "Ticket: ${ticket_id}"
			echo "Summary: Test Ticket"
		elif [[ "$1" == "jira" && "$2" == "workitem" && "$3" == "comment" && "$4" == "list" && "$5" == "--key" ]]; then
			return 1
		else
			return 1
		fi

		return 0
	}

	return 0
}

mock_acli_success

@test "check_jira:: succeeds when dependencies and auth pass" {
	run check_jira
	[[ "$status" -eq 0 ]]
}

@test "check_jira:: fails when acli is missing" {
	command() {
		[[ "$1" == "-v" && "$2" == "acli" ]] && return 1
		builtin command "$@"
	}

	run check_jira
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "acli is required"

	unset -f command
}

@test "get_ticket_details_for_id:: fails when ticket_id is not set" {
	run get_ticket_details_for_id ""
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "ticket_id is not set"
}

@test "get_ticket_details_for_id:: outputs ticket details" {
	run get_ticket_details_for_id "PROJ-123"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "Ticket: PROJ-123"
	echo "$output" | grep -q "Summary: Test Ticket"
}

@test "get_ticket_details_for_id:: returns not-found when acli view fails" {
	unset -f acli
	mock_acli_view_failure
	run get_ticket_details_for_id "PROJ-123"
	[[ "$status" -eq 2 ]]
	! echo "$output" | grep -q "Ticket: PROJ-123"
}

@test "get_ticket_details_for_id:: fails when comment list call fails" {
	unset -f acli
	mock_acli_comment_failure
	run get_ticket_details_for_id "PROJ-123"
	[[ "$status" -eq 1 ]]
	! echo "$output" | grep -q "Ticket: PROJ-123"
	echo "$output" | grep -q "Failed to retrieve comments"
}

@test "validate_jira_auth:: succeeds when acli jira auth status works" {
	run validate_jira_auth
	[[ "$status" -eq 0 ]]
}

@test "validate_jira_auth:: fails when authentication check fails" {
	unset -f acli
	mock_acli_auth_failure
	run validate_jira_auth
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "Atlassian CLI is not authenticated"
	echo "$output" | grep -q "acli jira auth login"
}

@test "integration:: rejects direct script execution" {
	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tests/helpers/bats-setup.sh"
	run assert_rejects_direct_execution "${SCRIPT}"
	[[ "$status" -eq 0 ]]
}
