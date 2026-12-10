# Finds a Python 3 for the hooks: $ACX_PYTHON (or $FF_PYTHON, its name before the rename), the
# project's ..\.tools\python.cmd (the venv made from the copied interpreter, which rebuilds itself
# when missing), then python3 / python.
# (On Windows "python" may be the Microsoft Store stub, which is skipped.)
for PY in "$ACX_PYTHON" "$FF_PYTHON" "$(git rev-parse --show-toplevel)/../.tools/python.cmd" python3 python; do
    [ -n "$PY" ] || continue
    if "$PY" -c "import sys; sys.exit(sys.version_info < (3, 10))" >/dev/null 2>&1; then
        break
    fi
    PY=""
done
if [ -z "$PY" ]; then
    echo "[devflow] Python 3.10+ not found: set ACX_PYTHON" >&2
    exit 1
fi
