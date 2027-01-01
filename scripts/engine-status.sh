#!/usr/bin/env bash
#
# List the engine status blocks of the Lua modules, and check them.
#
# A block states why some code depends on Quarto 1 or on Quarto 2 (q2):
#
#     --- Engine status: workaround (q2).
#     --- Reason: q2 has no `quarto.brand`.
#     --- Upstream: not filed
#     --- Remove when: q2 gives `quarto.brand` to filters.
#
# The status is `workaround`, `by design` or `undecided`. `by design` has no
# `Remove when:`, and needs a link. The line `Engine status: none.` is a block
# on its own, for a function with no engine branch, so it covers no engine test.
#
# The script prints one line for each block, with a tab between the values:
# the status, `<file>:<function>`, and the upstream.
#
# Exit status: 0 when every rule passes, 1 when a rule fails, 2 on a usage error.
#
# @license MIT
# @copyright 2026 Mickaël Canouil
# @author Mickaël Canouil

set -euo pipefail

usage() {
	cat <<'EOF'
Usage: engine-status.sh [--upstream] [<modules directory>]

  --upstream  Add the state of each linked GitHub issue. Needs gh and a network.

The default directory is the `modules` directory beside `scripts`.
EOF
}

usage_error() {
	printf 'Error: %s\n' "$1" >&2
	usage >&2
	exit 2
}

upstream=0
modules=""
while (($# > 0)); do
	case "$1" in
	--upstream) upstream=1 ;;
	-h | --help)
		usage
		exit 0
		;;
	-*) usage_error "unknown option $1" ;;
	*)
		[[ -z "${modules}" ]] || usage_error "more than one directory: ${modules} and $1"
		modules="$1"
		;;
	esac
	shift
done
if [[ -z "${modules}" ]]; then
	modules="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/modules"
fi
[[ -d "${modules}" ]] || usage_error "${modules} is not a directory"

# Print the blocks of one module, and each broken rule on standard error.
scan() {
	awk -v file="$(basename "$1")" '
		BEGIN {
			names[1] = "Reason:"
			names[2] = "Upstream:"
			names[3] = "Remove when:"
			fields = 0
			next_field = 1
		}

		function fail(line, reason) {
			printf "%s:%d: %s\n", file, line, reason > "/dev/stderr"
			failed = 1
		}

		# Remove the comments of a line. `closing` holds the end of a comment
		# that runs over more than one line.
		function strip_comments(line,    out, at, char, quote) {
			out = ""
			quote = ""
			while (line != "") {
				if (closing != "") {
					at = index(line, closing)
					if (at == 0) return out
					line = substr(line, at + length(closing))
					closing = ""
					continue
				}
				char = substr(line, 1, 1)
				if (quote != "") {
					if (char == "\\") {
						out = out substr(line, 1, 2)
						line = substr(line, 3)
						continue
					}
					if (char == quote) quote = ""
				} else if (char == "\"" || char == "\047") {
					quote = char
				} else if (match(line, /^--\[=*\[/)) {
					closing = substr(line, 3, RLENGTH - 2)
					gsub(/\[/, "]", closing)
					line = substr(line, RLENGTH + 1)
					continue
				} else if (substr(line, 1, 2) == "--") {
					return out
				}
				out = out char
				line = substr(line, 2)
			}
			return out
		}

		# The last part of the name of a function that starts in column 1.
		function function_name(line) {
			if (line ~ /^(local[ \t]+)?function[ \t]+[A-Za-z_]/) {
				sub(/^(local[ \t]+)?function[ \t]+/, "", line)
				sub(/[ \t]*\(.*$/, "", line)
			} else if (line ~ /^(local[ \t]+)?[A-Za-z_][A-Za-z0-9_.]*[ \t]*=[ \t]*function/) {
				sub(/^local[ \t]+/, "", line)
				sub(/[ \t]*=.*$/, "", line)
			} else {
				return ""
			}
			sub(/^.*[.:]/, "", line)
			return line
		}

		function start_block(text,    status) {
			block_line = NR
			fields = 0
			next_field = 1
			blocks++
			upstreams[blocks] = "-"
			if (text == "Engine status: none.") {
				statuses[blocks] = "none"
				return
			}
			covered = 1
			status = text
			sub(/^Engine status:[ \t]*/, "", status)
			if (status !~ / \((q2|Quarto 1)\)\.$/) {
				fail(NR, "the status must end with the engine, (q2) or (Quarto 1), and a full stop, or be `none.`: " text)
				skip = 1
			}
			sub(/[ \t]*\([^)]*\)\.?$/, "", status)
			statuses[blocks] = status
			if (status != "workaround" && status != "by design" && status != "undecided") {
				fail(NR, "unknown status \"" status "\"; use one of: workaround, by design, undecided")
				skip = 1
			}
			fields = skip ? 0 : (status == "by design" ? 2 : 3)
		}

		function read_field(text,    name, value) {
			name = names[next_field]
			value = substr(text, length(name) + 1)
			sub(/^[ \t]+/, "", value)
			if (index(text, name) != 1 || value == "") {
				fail(NR, "missing \"" name "\" in the block of status \"" statuses[blocks] "\"")
				fields = 0
				skip = 1
				return
			}
			if (name == "Upstream:") {
				upstreams[blocks] = value
				if (value !~ /^https?:\/\/[^ \t]+$/) {
					if (statuses[blocks] == "by design") {
						fail(NR, "\"by design\" needs a link to the decision in \"Upstream:\"")
					} else if (value != "not filed") {
						fail(NR, "\"Upstream:\" must be a link or `not filed`")
					}
				}
			}
			next_field++
		}

		{
			text = ""
			if (closing == "" && $0 ~ /^[ \t]*--/) {
				text = $0
				sub(/^[ \t]*-+[ \t]*/, "", text)
				sub(/[ \t]+$/, "", text)
			}
			code = strip_comments($0)

			if (next_field <= fields) {
				read_field(text)
			} else if (index(text, "Engine status:") == 1) {
				skip = 0
				start_block(text)
			} else if (blocks > 0 && !skip && text ~ /^(Reason|Upstream|Remove when):/) {
				fail(NR, "unexpected \"" substr(text, 1, index(text, ":")) "\" in the block of status \"" statuses[blocks] "\"")
			}

			if (code ~ /^[ \t]*$/) next

			name = function_name(code)
			if (name != "") current = name
			if (file == "engine.lua" && blocks == 0 && code ~ /^(function[ \t]+M[.:]|M\.[A-Za-z0-9_]+[ \t]*=[ \t]*function)/) {
				fail(NR, "public function `" name "` has no engine status block")
			}
			for (i = 1; i <= blocks; i++) {
				printf "%s\t%s:%s\t%s\n", statuses[i], file, (current == "" ? "-" : current), upstreams[i]
			}
			# `none` covers no engine test, except in the function that defines it.
			if (blocks > 0 && current ~ /^is_quarto_?[12]$/) covered = 1
			blocks = 0

			if (!covered && match(code, /is_quarto_?[12]\(|quarto\.version|quarto_field\([\047"]version[\047"]\)|_quarto\.[A-Za-z]+/)) {
				fail(NR, "`" substr(code, RSTART, RLENGTH) "` has no engine status block above it")
			}
			if ($0 == "end") {
				covered = 0
				current = ""
			}
		}

		END {
			if (next_field <= fields) fail(NR, "missing \"" names[next_field] "\" at the end of the file")
			else if (blocks > 0) fail(block_line, "no code follows this engine status block")
			exit failed
		}
	' "$1"
}

# The state of a GitHub issue or pull request, or `-` for another link.
upstream_state() {
	local link="$1" path
	case "${link}" in
	https://github.com/*/*/issues/* | https://github.com/*/*/pull/*) ;;
	*)
		printf -- '-\n'
		return 0
		;;
	esac
	path="${link#https://github.com/}"
	gh issue view "$(basename "${path%%#*}")" -R "$(cut -d/ -f1,2 <<<"${path}")" --json state --jq .state </dev/null
}

status=0
files=0
records=""
for module in "${modules}"/*.lua; do
	[[ -f "${module}" ]] || continue
	files=$((files + 1))
	found="$(scan "${module}")" || status=1
	[[ -z "${found}" ]] || records+="${found}"$'\n'
done
((files > 0)) || usage_error "${modules} has no Lua module"

if ((upstream == 0)); then
	printf '%s' "${records}"
	exit "${status}"
fi

while IFS=$'\t' read -r kind place link; do
	[[ -n "${kind}" ]] || continue
	if ! state="$(upstream_state "${link}")"; then
		printf 'Error: could not read the state of %s with gh.\n' "${link}" >&2
		state="unknown"
		status=1
	fi
	printf '%s\t%s\t%s\t%s\n' "${kind}" "${place}" "${link}" "${state}"
done <<<"${records}"
exit "${status}"
