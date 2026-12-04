#!/usr/bin/env bats
#
# Test suite for tools/lib/tickets.sh
#

# Resolve paths and initialize shared fixtures
#
# Side Effects:
# - Exports GIT_ROOT, SCRIPT, and HELPER
# - Sources HELPER and initializes shared fixtures
#
# Returns:
# - 0 on success
setup_file() {
	# shellcheck disable=SC1090
	source "$(git rev-parse --show-toplevel)/tests/helpers/bats-setup.sh"
	bats_resolve_paths "tools/lib/tickets.sh" || return 1
	# shellcheck disable=SC1090
	source "${HELPER}"
	init_shared_fixtures || return 1

	return 0
}

# Source libs and export REPO_PATH
#
# Side Effects:
# - Sources HELPER and shared libs
# - Exports REPO_PATH
#
# Returns:
# - 0 on success
setup() {
	TEST_DIR="${BATS_TEST_TMPDIR:-$(mktemp -d)}"
	export TEST_DIR
	cd "${GIT_ROOT}" || return 1
	# shellcheck disable=SC1090
	source "${HELPER}"
	# shellcheck disable=SC1090
	source "${GIT_ROOT}/tests/helpers/bats-setup.sh"
	bats_source_libs
	export REPO_PATH

	return 0
}

# Returns stub ticket details for write_ticket_details tests
#
# Inputs:
# - $1: ticket id
#
# Outputs:
# - One Ticket line to stdout
#
# Returns:
# - 0 on success
# - 1 when ticket id is missing
fake_fetch() {
	local ticket_id="${1:-}"

	[[ -z "${ticket_id}" ]] && return 1

	echo "Ticket: ${ticket_id}"

	return 0
}

@test "extract_ticket_ids_from_text:: fails when message is not set" {
	run extract_ticket_ids_from_text ""
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "message is not set"
}

@test "extract_ticket_ids_from_text:: extracts from loose type-scope prefixes" {
	run extract_ticket_ids_from_text "feat(PROJ-42): add thing"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "PROJ-42"

	run extract_ticket_ids_from_text "bug(proj-9), fix crash"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "PROJ-9"

	run extract_ticket_ids_from_text "fix(Team-7) more logs"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "TEAM-7"
}

@test "extract_ticket_ids_from_text:: is case-insensitive and uppercases IDs" {
	run extract_ticket_ids_from_text "chore(abc-1): deps"
	[[ "$status" -eq 0 ]]
	[[ "$output" == "ABC-1" ]]
}

@test "extract_ticket_ids_from_text:: ignores tickets past TICKET_PREFIX_LEN" {
	TICKET_PREFIX_LEN=20
	run extract_ticket_ids_from_text "short subject then PROJ-999 later"
	[[ "$status" -eq 0 ]]
	[[ -z "$output" ]]
}

@test "validate_subject_prefix:: accepts loose separators and bug type" {
	run validate_subject_prefix "feat(PROJ-42): add thing"
	[[ "$status" -eq 0 ]]

	run validate_subject_prefix "bug(ticket), add thing"
	[[ "$status" -eq 0 ]]

	run validate_subject_prefix "fix(ticket) add thing"
	[[ "$status" -eq 0 ]]
}

@test "validate_subject_prefix:: rejects missing scope or unknown type" {
	run validate_subject_prefix "feat: no scope"
	[[ "$status" -eq 1 ]]

	run validate_subject_prefix "unknown(ticket): nope"
	[[ "$status" -eq 1 ]]

	run validate_subject_prefix ""
	[[ "$status" -eq 1 ]]
}

@test "extract_ticket_ids:: fails when commit is not set" {
	run extract_ticket_ids ""
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "commit is not set"
}

@test "extract_ticket_ids:: extracts from feat-scope commit subjects" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "feat(PROJ-42), loose separator subject" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	REPO_PATH=""

	run extract_ticket_ids "${commit}"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "PROJ-42"
}

@test "extract_ticket_ids:: returns empty when no tickets found" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "No ticket here" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	REPO_PATH=""

	run extract_ticket_ids "${commit}"
	[[ "$status" -eq 0 ]]
	[[ -z "$output" ]]
}

@test "extract_ticket_ids:: extracts single ticket ID" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "PROJ-123: Fix bug" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	REPO_PATH=""

	run extract_ticket_ids "${commit}"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "PROJ-123"
}

@test "extract_ticket_ids:: extracts alphanumeric project keys like TEAM" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "TEAM-456: Platform work" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	REPO_PATH=""

	run extract_ticket_ids "${commit}"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "TEAM-456"
}

@test "extract_ticket_ids:: extracts alphanumeric keys from merge commit branch names" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "Merge pull request #12 from org/feature/TEAM-789-login" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	REPO_PATH=""

	run extract_ticket_ids "${commit}"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "TEAM-789"
}

@test "extract_ticket_ids:: extracts multiple unique ticket IDs" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "PROJ-1 and PROJ-2 plus PROJ-1 again" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	REPO_PATH=""

	run extract_ticket_ids "${commit}"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "PROJ-1"
	echo "$output" | grep -q "PROJ-2"
	[[ $(echo "$output" | grep -c "PROJ-1") -eq 1 ]]
}

@test "extract_ticket_ids:: uses REPO_PATH when set" {
	local test_repo1="${TEST_DIR}/repo1"
	local test_repo2="${TEST_DIR}/repo2"
	create_worktree_repo "${test_repo1}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "PROJ-111: First repo" >/dev/null 2>&1
	create_worktree_repo "${test_repo2}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "PROJ-222: Second repo" >/dev/null 2>&1

	local commit
	commit=$(git -C "${test_repo2}" rev-parse HEAD)
	REPO_PATH="${test_repo2}"

	run extract_ticket_ids "${commit}"
	[[ "$status" -eq 0 ]]
	echo "$output" | grep -q "PROJ-222"
	echo "$output" | grep -v -q "PROJ-111"
}

@test "write_ticket_details:: fails when commit is not set" {
	local output_file="${TEST_DIR}/output/tickets.txt"
	mkdir -p "$(dirname "${output_file}")"

	run write_ticket_details "" "${output_file}" fake_fetch
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "commit or output file is not set"
}

@test "write_ticket_details:: fails when output file is not set" {
	run write_ticket_details "abc123" "" fake_fetch
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "commit or output file is not set"
}

@test "write_ticket_details:: fails when commit directory does not exist" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "PROJ-123: Test" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	local output_file="${TEST_DIR}/nonexistent/tickets.txt"

	run write_ticket_details "${commit}" "${output_file}" fake_fetch
	[[ "$status" -eq 1 ]]
	echo "$output" | grep -q "Commit directory does not exist"
}

@test "write_ticket_details:: writes fetched details to file" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "PROJ-123: Test ticket" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	REPO_PATH=""
	local output_file="${TEST_DIR}/output/tickets.txt"
	mkdir -p "$(dirname "${output_file}")"

	run write_ticket_details "${commit}" "${output_file}" fake_fetch
	[[ "$status" -eq 0 ]]
	[[ -f "${output_file}" ]]
	grep -q "Ticket: PROJ-123" "${output_file}"
}

@test "write_ticket_details:: returns success when no tickets found" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "No ticket here" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	local output_file="${TEST_DIR}/output/tickets.txt"
	mkdir -p "$(dirname "${output_file}")"

	run write_ticket_details "${commit}" "${output_file}" fake_fetch
	[[ "$status" -eq 0 ]]
	[[ ! -f "${output_file}" ]]
}

@test "write_ticket_details:: stays quiet on not-found status" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "PROJ-123: missing elsewhere" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	local output_file="${TEST_DIR}/output/tickets.txt"
	mkdir -p "$(dirname "${output_file}")"

	fake_fetch() {
		return 2
	}

	run write_ticket_details "${commit}" "${output_file}" fake_fetch
	[[ "$status" -eq 0 ]]
	[[ ! -f "${output_file}" ]]
	! echo "$output" | grep -q "Failed to fetch"
}

@test "write_ticket_details:: logs hard fetch failures" {
	local test_repo="${TEST_DIR}/test_repo"
	create_worktree_repo "${test_repo}"
	echo "test" >file.txt
	git add file.txt
	git commit -m "PROJ-123: hard failure" >/dev/null 2>&1

	local commit
	commit=$(git rev-parse HEAD)
	local output_file="${TEST_DIR}/output/tickets.txt"
	mkdir -p "$(dirname "${output_file}")"

	fake_fetch() {
		echo "fake_fetch:: transport failed" >&2
		return 1
	}

	run write_ticket_details "${commit}" "${output_file}" fake_fetch
	[[ "$status" -eq 1 ]]
	[[ ! -f "${output_file}" ]]
	echo "$output" | grep -q "Failed to fetch: PROJ-123"
}
