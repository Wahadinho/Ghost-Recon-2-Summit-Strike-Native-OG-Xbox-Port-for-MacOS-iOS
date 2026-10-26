#!/usr/bin/env bash
# Full regeneration: XBE -> C -> build. ~30 min. Only needed after changing
# seed_functions.json, manual_functions.json, trace_functions.json or the
# recompiler (xboxrecomp/tools/*). Close summitstrike.exe first.
#   tools/regen.sh            all steps
#   tools/regen.sh recomp     skip disassembly (only trace/manual list or recompiler changed)
#
# Summit Strike's pipeline lives in its own folders, so the two titles never
# overwrite each other's analysis:
#   game_files_ss/default.xbe     the XBE
#   tools/disasm/output_ss/       disassembly
#   tools/func_id/output_ss/      function identification
#   tools/abi_analysis/output_ss/ ABI recovery
set -o pipefail
cd "$(dirname "$0")/../../xboxrecomp" || exit 1
G=game_files_ss
P=../summitstrike
if [ "${1:-all}" = all ]; then
  echo "[1/4] disasm (~8 min)"; python -m tools.disasm $G/default.xbe --output tools/disasm/output_ss --analysis-json $G/ss_analysis.json --force --seed-functions $P/seed_functions.json > $G/regen_disasm.log 2>&1 || exit 1
  echo "[2/4] func_id";  python -m tools.func_id $G/default.xbe --functions tools/disasm/output_ss/functions.json --strings tools/disasm/output_ss/strings.json --xrefs tools/disasm/output_ss/xrefs.json --output tools/func_id/output_ss > $G/regen_funcid.log 2>&1 || exit 1
  echo "[3/4] abi";      python -m tools.abi_analysis $G/default.xbe --functions tools/disasm/output_ss/functions.json --identified tools/func_id/output_ss/identified_functions.json --output-dir tools/abi_analysis/output_ss > $G/regen_abi.log 2>&1 || exit 1
fi
echo "[4/4] recomp (~4 min)"
python -m tools.recomp $G/default.xbe --all --split 250 --gen-dir $P/src/recomp/gen \
    --disasm-dir tools/disasm/output_ss --func-id-dir tools/func_id/output_ss \
    --abi-dir tools/abi_analysis/output_ss \
    --manual-functions $P/manual_functions.json \
    --trace-functions $P/trace_functions.json \
    --mmio-functions $P/mmio_functions.json > $G/regen_recomp.log 2>&1 || exit 1
tail -2 $G/regen_recomp.log
echo "build (~15 min, all generated chunks)"
cmake --build $P/build --config Release -- -m:8 -v:m > $G/regen_build.log 2>&1
echo "build rc=$?"; grep -E " error " $G/regen_build.log | head
