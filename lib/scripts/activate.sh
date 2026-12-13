# Sourced by pixi on activation (see [activation] in pixi.toml).
#
# Points CREATE_LIBRARY at the compiled library `pixi run native` builds,
# which every program built against the source calls into (see
# lib/src/create/_native.mojo). The test scripts set it to a copy of their own.
case "$(uname)" in
    Darwin) CREATE_LIBRARY="$PIXI_PROJECT_ROOT/build/lib/libcreate.dylib" ;;
    *) CREATE_LIBRARY="$PIXI_PROJECT_ROOT/build/lib/libcreate.so" ;;
esac
export CREATE_LIBRARY
#
# Prefers the system's libdrm over the environment's. SDL creates its GL
# context through the host's Mesa driver, which is built against the host's
# libdrm, but the environment's lib directory comes first on the search path,
# so Mesa gets conda-forge's copy instead. Once that copy is older than the
# one Mesa was built against, the driver fails to load on a missing symbol,
# and SDL reports it only as "Couldn't find matching GLX visual" or "Could
# not get EGL display". Preloading the system copies puts them first.
#
# Only a copy for this machine's architecture, as ldconfig names it, is
# preloaded. A no-op where ldconfig knows no system libdrm (a container, say).
case "$(uname -m)" in
    x86_64) _abi=x86-64 ;;
    aarch64) _abi=AArch64 ;;
    *) _abi= ;;
esac
for _lib in libdrm.so.2 libdrm_amdgpu.so.1 libdrm_intel.so.1 \
    libdrm_nouveau.so.2 libdrm_radeon.so.1; do
    [ -n "$_abi" ] || break
    _path=$(/sbin/ldconfig -p 2>/dev/null | awk -v lib="$_lib" -v abi="$_abi" \
        '$1 == lib && index($0, "," abi ")") { print $NF; exit }')
    [ -n "$_path" ] && LD_PRELOAD="$_path${LD_PRELOAD:+ $LD_PRELOAD}"
done
unset _lib _path _abi
[ -n "${LD_PRELOAD:-}" ] && export LD_PRELOAD
