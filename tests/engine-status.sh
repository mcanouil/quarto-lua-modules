#!/usr/bin/env bash
#
# Tests for scripts/engine-status.sh. Each case writes one small module to a
# temporary directory and runs the script on it.
#
# Run it directly, from any directory:
#
#     tests/engine-status.sh
#
# @license MIT
# @copyright 2026 Mickaël Canouil
# @author Mickaël Canouil

set -euo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly ENGINE_STATUS="${TESTS_DIR}/../scripts/engine-status.sh"
WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "${WORK}"' EXIT

passed=0
failed=0

# expect_run <name> <exit status> <stdout|stderr> <text> <module file> [<option>]
# reads the module from standard input. The text must be in the given stream.
# An empty text means that the stream must be empty.
expect_run() {
	local name="$1" want="$2" stream="$3" text="$4" file="$5" status=0 found=1
	shift 5
	rm -rf "${WORK}/modules"
	mkdir -p "${WORK}/modules"
	cat >"${WORK}/modules/${file}"
	PATH="${WORK}/bin:${PATH}" "${ENGINE_STATUS}" "$@" "${WORK}/modules" \
		>"${WORK}/stdout" 2>"${WORK}/stderr" || status=$?
	if [[ -z "${text}" ]]; then
		[[ ! -s "${WORK}/${stream}" ]] || found=0
	else
		grep -qF -- "${text}" "${WORK}/${stream}" || found=0
	fi
	if [[ "${status}" == "${want}" && "${found}" == 1 ]]; then
		passed=$((passed + 1))
		printf 'ok   %s\n' "${name}"
	else
		failed=$((failed + 1))
		printf 'FAIL %s\n     exit %s, expected %s with "%s" on %s\n' \
			"${name}" "${status}" "${want}" "${text}" "${stream}"
		cat "${WORK}/stdout" "${WORK}/stderr" | sed 's/^/     /'
	fi
}

# A stand-in for gh, so that the suite runs offline.
mkdir -p "${WORK}/bin"
cat >"${WORK}/bin/gh" <<'EOF'
#!/usr/bin/env bash
[[ "$*" == *"issue view 12 -R quarto-dev/q2"* ]] || exit 1
printf 'CLOSED\n'
EOF
chmod +x "${WORK}/bin/gh"

expect_run "a valid workaround block is listed" 0 stdout $'workaround\tengine.lua:a\tnot filed' engine.lua <<'EOF'
--- Engine status: workaround (q2).
--- Reason: q2 has no `x`.
--- Upstream: not filed
--- Remove when: q2 gives `x`.
--- @return boolean
function M.a()
  return is_quarto1()
end
EOF

expect_run "by design needs no Remove when" 0 stdout $'by design\tengine.lua:a\thttps://example.org/decision' engine.lua <<'EOF'
--- Engine status: by design (q2).
--- Reason: q2 needs a key.
--- Upstream: https://example.org/decision
function M.a()
end
EOF

expect_run "by design needs a link" 1 stderr 'engine.lua:3: "by design" needs a link' engine.lua <<'EOF'
--- Engine status: by design (q2).
--- Reason: q2 needs a key.
--- Upstream: not filed
function M.a()
end
EOF

expect_run "by design refuses Remove when" 1 stderr 'engine.lua:4: unexpected "Remove when:"' engine.lua <<'EOF'
--- Engine status: by design (q2).
--- Reason: q2 needs a key.
--- Upstream: https://example.org/decision
--- Remove when: q2 changes.
function M.a()
end
EOF

expect_run "a workaround without Remove when is refused" 1 stderr 'missing "Remove when:"' engine.lua <<'EOF'
--- Engine status: workaround (q2).
--- Reason: q2 has no `x`.
--- Upstream: not filed
function M.a()
end
EOF

expect_run "fields out of order are refused" 1 stderr 'missing "Reason:"' engine.lua <<'EOF'
--- Engine status: undecided (Quarto 1).
--- Upstream: not filed
--- Reason: Quarto 1 has no `x`.
--- Remove when: Quarto 1 gives `x`.
function M.a()
end
EOF

expect_run "an unknown status names the three statuses" 1 stderr 'workaround, by design, undecided' engine.lua <<'EOF'
--- Engine status: temporary (q2).
--- Reason: q2 has no `x`.
--- Upstream: not filed
--- Remove when: q2 gives `x`.
function M.a()
end
EOF

expect_run "an unknown engine is refused" 1 stderr '(q2) or (Quarto 1)' engine.lua <<'EOF'
--- Engine status: workaround (Quarto 3).
--- Reason: q2 has no `x`.
--- Upstream: not filed
--- Remove when: q2 gives `x`.
function M.a()
end
EOF

expect_run "a public function of engine.lua needs a block" 1 stderr "engine.lua:4: public function \`b\`" engine.lua <<'EOF'
--- Engine status: none.
function M.a()
end
function M.b()
end
EOF

expect_run "a public function of another module needs no block" 0 stderr '' string.lua <<'EOF'
function M.b()
end
EOF

expect_run "an engine marker needs a block" 1 stderr "git.lua:5: \`quarto.version\`" git.lua <<'EOF'
--- Engine status: none.
function M.a()
end
function M.b()
  return quarto.version
end
EOF

expect_run "none does not cover an engine marker" 1 stderr "engine.lua:3: \`is_quarto1(\`" engine.lua <<'EOF'
--- Engine status: none.
function M.a()
  return is_quarto1()
end
EOF

expect_run "none is valid on the definition of is_quarto1" 0 stdout $'none\tengine.lua:is_quarto1\t-' engine.lua <<'EOF'
--- Engine status: none.
local function is_quarto1()
  return quarto.version < '2'
end
EOF

expect_run "none is valid on the definition of the public is_quarto_1" 0 stdout $'none\tengine.lua:is_quarto_1\t-' engine.lua <<'EOF'
--- Engine status: none.
function M.is_quarto_1()
  return quarto.version < '2'
end
EOF

expect_run "a call of the public is_quarto_2 needs a block" 1 stderr "engine.lua:3: \`is_quarto_2(\`" engine.lua <<'EOF'
--- Engine status: none.
function M.a()
  return M.is_quarto_2()
end
EOF

expect_run "a call of is_quarto2 needs a block" 1 stderr "engine.lua:3: \`is_quarto2(\`" engine.lua <<'EOF'
--- Engine status: none.
function M.a()
  return is_quarto2()
end
EOF

expect_run "a read of the version through quarto_field needs a block" 1 stderr "engine.lua:3: \`quarto_field('version')\`" engine.lua <<'EOF'
--- Engine status: none.
function M.a()
  return quarto_field('version')
end
EOF

expect_run "none is valid on the definition of is_quarto2" 0 stdout $'none\tengine.lua:is_quarto2\t-' engine.lua <<'EOF'
--- Engine status: none.
local function is_quarto2()
  return not is_quarto1()
end
EOF

expect_run "a block with no code after it is refused" 1 stderr 'git.lua:3: no code' git.lua <<'EOF'
function M.a()
end
--- Engine status: none.
EOF

expect_run "a public method of engine.lua needs a block" 1 stderr "engine.lua:1: public function \`a\`" engine.lua <<'EOF'
function M:a()
end
EOF

expect_run "a marker in a comment is ignored" 0 stderr '' git.lua <<'EOF'
--- Reads `quarto.version`.
--[[ is_quarto1()
quarto.version ]]
function M.b() -- _quarto.withScriptFile
end
EOF

expect_run "a marker after a string with two hyphens is seen" 1 stderr "git.lua:2: \`quarto.version\`" git.lua <<'EOF'
function M.b()
  return '---' .. quarto.version
end
EOF

expect_run "a block inside a function names that function" 0 stdout $'workaround\tgit.lua:b\tnot filed' git.lua <<'EOF'
function M.b()
  -- Engine status: workaround (Quarto 1).
  -- Reason: Quarto 1 has no `x`.
  -- Upstream: not filed
  -- Remove when: Quarto 1 gives `x`.
  return _quarto.x
end
EOF

expect_run "--upstream adds the state of the issue" 0 stdout $'https://github.com/quarto-dev/q2/issues/12\tCLOSED' git.lua --upstream <<'EOF'
--- Engine status: workaround (q2).
--- Reason: q2 has no `x`.
--- Upstream: https://github.com/quarto-dev/q2/issues/12
--- Remove when: q2 gives `x`.
function M.a()
end
EOF

expect_run "--upstream fails when the state cannot be read" 1 stderr 'issues/13' git.lua --upstream <<'EOF'
--- Engine status: workaround (q2).
--- Reason: q2 has no `x`.
--- Upstream: https://github.com/quarto-dev/q2/issues/13
--- Remove when: q2 gives `x`.
function M.a()
end
EOF

expect_run "an unknown option is a usage error" 2 stderr 'Usage:' git.lua --nope </dev/null

printf '\n%d checks, %d failed\n' "$((passed + failed))" "${failed}"
[[ "${failed}" -eq 0 ]]
