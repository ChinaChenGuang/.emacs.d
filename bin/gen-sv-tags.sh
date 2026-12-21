#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REGEX_FILE="$(cd "${SCRIPT_DIR}/.." && pwd)/etc/sv-etags.regex"
ETAGS_BIN="$(command -v etags || true)"

usage() {
  cat <<'EOF'
Usage:
  gen-sv-tags.sh [PROJECT_DIR]
  gen-sv-tags.sh -f <filelist> [PROJECT_DIR]

Generates an Emacs etags TAGS file for SystemVerilog/Verilog projects.
EOF
}

if [[ -z "${ETAGS_BIN}" ]]; then
  echo "Error: etags executable not found in PATH." >&2
  exit 1
fi

if [[ ! -f "${REGEX_FILE}" ]]; then
  echo "Error: regex rules file not found: ${REGEX_FILE}" >&2
  exit 1
fi

FILELIST=""
while getopts ":f:h" opt; do
  case "${opt}" in
    f) FILELIST="${OPTARG}" ;;
    h) usage; exit 0 ;;
    :) echo "Error: -${OPTARG} requires an argument." >&2; exit 1 ;;
    \?) echo "Error: unknown option -${OPTARG}." >&2; usage >&2; exit 1 ;;
  esac
done
shift $((OPTIND - 1))

PROJECT_DIR="${1:-.}"
if [[ ! -d "${PROJECT_DIR}" ]]; then
  echo "Error: project directory not found: ${PROJECT_DIR}" >&2
  exit 1
fi
PROJECT_DIR="$(cd "${PROJECT_DIR}" && pwd)"

OUT_TAGS="${PROJECT_DIR}/TAGS"
TMP_TAGS="${PROJECT_DIR}/TAGS.tmp.$$"
TMP_LIST="$(mktemp)"

cleanup() {
  rm -f "${TMP_TAGS}" "${TMP_LIST}"
}
trap cleanup EXIT

if [[ -n "${FILELIST}" ]]; then
  if [[ ! -f "${FILELIST}" ]]; then
    echo "Error: filelist not found: ${FILELIST}" >&2
    exit 1
  fi
  FILELIST_ABS="$(cd "$(dirname "${FILELIST}")" && pwd)/$(basename "${FILELIST}")"
  FILELIST_DIR="$(dirname "${FILELIST_ABS}")"
  python3 - "${FILELIST_ABS}" "${FILELIST_DIR}" "${PROJECT_DIR}" > "${TMP_LIST}" <<'PYEOF'
import os, re, sys

filelist_path, filelist_dir, project_dir = sys.argv[1], sys.argv[2], sys.argv[3]
sv_exts = {".sv", ".svh", ".v", ".vh", ".vp"}
seen = set()

def expand_vars(s):
    return os.path.expandvars(s)

with open(filelist_path, "r", encoding="utf-8", errors="ignore") as f:
    for raw in f:
        line = raw.strip()
        if not line or line.startswith("#") or line.startswith("//"):
            continue
        # Strip inline // comments
        line = re.sub(r"\s*//.*$", "", line).strip()
        if not line or line.startswith("+") or line.startswith("-"):
            continue
        line = expand_vars(line)
        candidates = []
        if os.path.isabs(line):
            candidates.append(line)
        else:
            candidates.append(os.path.join(filelist_dir, line))
            candidates.append(os.path.join(project_dir, line))
        for cand in candidates:
            norm = os.path.normpath(cand)
            if os.path.isfile(norm):
                ext = os.path.splitext(norm)[1].lower()
                if ext in sv_exts and norm not in seen:
                    seen.add(norm)
                    sys.stdout.buffer.write(norm.encode("utf-8") + b"\0")
                break
PYEOF
else
  find "${PROJECT_DIR}" \
    \( -name .git -o -name .svn -o -name .hg -o -name simv.daidir -o -name csrc \
       -o -name work -o -name build -o -name obj_dir -o -name verdiLog \
       -o -name INCA_libs -o -name xcelium.d -o -name DVEfiles -o -name node_modules \) -prune \
    -o -type f \( -iname '*.sv' -o -iname '*.svh' -o -iname '*.v' -o -iname '*.vh' -o -iname '*.vp' \) -print0 \
    | sort -z > "${TMP_LIST}"
fi

FILE_COUNT="$(python3 -c '
import sys
data = open(sys.argv[1], "rb").read()
print(len([x for x in data.split(b"\0") if x]))
' "${TMP_LIST}")"

if [[ "${FILE_COUNT}" -eq 0 ]]; then
  echo "Error: no SystemVerilog/Verilog files found to index in ${PROJECT_DIR}." >&2
  exit 1
fi

: > "${TMP_TAGS}"
xargs -0 -r "${ETAGS_BIN}" -a -o "${TMP_TAGS}" --language=none --regex="@${REGEX_FILE}" < "${TMP_LIST}"
mv -f "${TMP_TAGS}" "${OUT_TAGS}"
echo "Indexed ${FILE_COUNT} file(s) -> ${OUT_TAGS}"
