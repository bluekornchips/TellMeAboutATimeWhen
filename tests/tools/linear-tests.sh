#!/usr/bin/env bats
#
# Test suite for tools/linear.sh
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
	bats_resolve_paths "tools/linear.sh" || return 1

	return 0
}

# Source libs and install the default Linear mock
#
# Side Effects:
# - Sources shared libs and SCRIPT
# - Exports REPO_PATH and LINEAR_API_KEY
# - Installs mock_linear_success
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
	LINEAR_API_KEY="test-linear-key"
	export LINEAR_API_KEY
	mock_linear_success

	return 0
}

# Builds a GraphQL issue payload for the given issue id
#
# Inputs:
# - $1: issue id, defaults to PROJ-123
#
# Outputs:
# - Issue JSON to stdout
#
# Returns:
# - 0 on success
issue_json() {
	local issue_id="${1:-PROJ-123}"

	jq -n --arg id "${issue_id}" '{
		data: {
			issue: {
				identifier: $id,
				title: "Test Ticket",
				description: "Body",
				url: "https://linear.app/team/issue/\($id)",
				state: { name: "In Progress" },
				assignee: { name: "Test User" },
				comments: {
					nodes: [
						{
							body: "Comment 1",
							createdAt: "2025-01-20T00:00:00.000Z",
							user: { name: "User A" }
						},
						{
							body: "Comment 2",
							createdAt: "2025-01-21T00:00:00.000Z",
							user: { name: "User B" }
						}
					]
				}
			}
		}
	}'

	return 0
}

# Installs a GraphQL stub that returns viewer and issue payloads
#
# Side Effects:
# - Defines linear_graphql_request in the current shell
#
# Returns:
# - 0 always
# shellcheck disable=SC2329
mock_linear_success() {
	linear_graphql_request() {
		local query="${1:-}"
		local variables_json="${2:-}"

		if [[ -z "${variables_json}" ]]; then
			variables_json="{}"
		fi

		if [[ "${query}" == *"viewer"* ]]; then
			echo '{"data":{"viewer":{"id":"user-1"}}}'
			return 0
		fi

		local issue_id
		issue_id=$(echo "${variables_json}" | jq -r '.id // empty')
		[[ -z "${issue_id}" ]] && return 1

		issue_json "${issue_id}"
		return 0
	}

	return 0
}

# Installs a GraphQL stub that returns an auth error payload
#
# Side Effects:
# - Defines linear_graphql_request in the current shell
#
# Returns:
# - 0 always
# shellcheck disable=SC2329
mock_linear_auth_failure() {
	linear_graphql_request() {
		echo '{"errors":[{"message":"Authentication required"}]}'
		return 0
	}

	return 0
}

# Installs a GraphQL stub that returns a null issue
#
# Side Effects:
# - Defines linear_graphql_request in the current shell
#
# Returns:
# - 0 always
# shellcheck disable=SC2329
mock_linear_issue_failure() {
	linear_graphql_request() {
		local query="${1:-}"

		if [[ "${query}" == *"viewer"* ]]; then
			echo '{"data":{"viewer":{"id":"user-1"}}}'
			return 0
		fi

		echo '{"data":{"issue":null}}'
		return 0
	}

	return 0
}

# Installs a GraphQL stub that returns an issue with no comments
#
# Side Effects:
# - Defines linear_graphql_request in the current shell
#
# Returns:
# - 0 always
# shellcheck disable=SC2329
mock_linear_empty_comments() {
	linear_graphql_request() {
		local query="${1:-}"
		local variables_json="${2:-}"

		if [[ -z "${variables_json}" ]]; then
			variables_json="{}"
		fi

		if [[ "${query}" == *"viewer"* ]]; then
			echo '{"data":{"viewer":{"id":"user-1"}}}'
			return 0
		fi

		local issue_id
		issue_id=$(echo "${variables_json}" | jq -r '.id // empty')
		jq -n --arg id "${issue_id}" '{
			data: {
				issue: {
					identifier: $id,
					title: "Test Ticket",
					description: "Body",
					url: "https://linear.app/team/issue/\($id)",
					state: { name: "In Progress" },
					assignee: null,
					comments: { nodes: [] }
				}
			}
		}'
		return 0
	}

	return 0
}

@test "check_linear_dependencies:: fails when curl is not installed" {
	command() {
		[[ "$1" == "-v" && "$2" == "curl" ]] && return 1
		builtin command "$@"
	}

	run check_linear_dependencies
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "curl is required"

	unset -f command
}

@test "check_linear_dependencies:: fails when jq is not installed" {
	command() {
		[[ "$1" == "-v" && "$2" == "jq" ]] && return 1
		builtin command "$@"
	}

	run check_linear_dependencies
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "jq is required"

	unset -f command
}

@test "check_linear_dependencies:: succeeds when curl and jq are available" {
	run check_linear_dependencies
	[[ "$status" -eq 0 ]]
}

@test "get_issue_details_for_id:: fails when issue_id is not set" {
	run get_issue_details_for_id ""
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "issue_id is not set"
}

@test "get_issue_details_for_id:: outputs issue details and comments" {
	run get_issue_details_for_id "PROJ-123"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "Issue: PROJ-123"
	echo "$output" | grep -q "Title: Test Ticket"
	echo "$output" | grep -q "Comment 1"
}

@test "get_issue_details_for_id:: returns not-found when the issue is missing" {
	unset -f linear_graphql_request
	mock_linear_issue_failure
	run get_issue_details_for_id "PROJ-123"
	[[ "$status" -eq 2 ]]
	[[ -z "$output" ]]
}

@test "get_issue_details_for_id:: fails loudly when GraphQL request fails" {
	unset -f linear_graphql_request
	linear_graphql_request() {
		echo "linear_graphql_request:: GraphQL request failed" >&2
		return 1
	}

	run get_issue_details_for_id "PROJ-123"
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "Failed to retrieve issue details"
}

@test "get_issue_details_for_id:: succeeds when comments are empty" {
	unset -f linear_graphql_request
	mock_linear_empty_comments
	run get_issue_details_for_id "PROJ-123"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "Issue: PROJ-123"
	echo "$output" | grep -q "Comments:"
	echo "$output" | grep -q "(none)"
}

@test "validate_linear_auth:: succeeds when the viewer query returns an id" {
	run validate_linear_auth
	[[ "$status" -eq 0 ]]
}

@test "validate_linear_auth:: fails when LINEAR_API_KEY is missing" {
	unset LINEAR_API_KEY
	run validate_linear_auth
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "LINEAR_API_KEY is not set"
	echo "$output" | grep -q "linear.app/settings/account/security"
}

@test "validate_linear_auth:: fails when authentication check fails" {
	unset -f linear_graphql_request
	mock_linear_auth_failure
	run validate_linear_auth
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "Linear GraphQL authentication failed"
}

@test "linear_graphql_request:: fails when query is not set" {
	unset -f linear_graphql_request
	# shellcheck disable=SC1090
	source "${SCRIPT}"

	run linear_graphql_request ""
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "query is not set"
}

@test "linear_graphql_request:: accepts an explicit empty JSON object" {
	unset -f linear_graphql_request
	# shellcheck disable=SC1090
	source "${SCRIPT}"

	curl() {
		echo '{"data":{"viewer":{"id":"user-1"}}}'
		return 0
	}

	run linear_graphql_request "query { viewer { id } }" '{}'
	unset -f curl
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q '"id":"user-1"'
}

@test "linear_graphql_request:: defaults variables to an empty JSON object" {
	unset -f linear_graphql_request
	# shellcheck disable=SC1090
	source "${SCRIPT}"

	curl() {
		echo '{"data":{"viewer":{"id":"user-1"}}}'
		return 0
	}

	run linear_graphql_request "query { viewer { id } }"
	unset -f curl
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q '"id":"user-1"'
}

@test "validate_linear_auth:: succeeds when called with the real GraphQL helper" {
	unset -f linear_graphql_request
	# shellcheck disable=SC1090
	source "${SCRIPT}"

	curl() {
		echo '{"data":{"viewer":{"id":"user-1"}}}'
		return 0
	}

	run validate_linear_auth
	unset -f curl
	[[ "$status" -eq 0 ]]
}

@test "integration:: rejects direct script execution" {
	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tests/helpers/bats-setup.sh"
	run assert_rejects_direct_execution "${SCRIPT}"
	[[ "$status" -eq 0 ]]
}
