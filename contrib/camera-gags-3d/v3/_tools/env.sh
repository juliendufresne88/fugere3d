# Environnement commun des scripts v3 : tout le build, les caches et TMPDIR restent dans v3/_tmp/.
V3="$HOME/TetrisGilligan/contrib/camera-gags-3d/v3"
CLTF=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
CLTL=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
export TMPDIR="$V3/_tmp/tmpdir/"
export CLANG_MODULE_CACHE_PATH="$V3/_tmp/clang-module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$V3/_tmp/clang-module-cache"
mkdir -p "$TMPDIR" "$CLANG_MODULE_CACHE_PATH" "$V3/_logs"
SPM=(--package-path "$V3" --scratch-path "$V3/_tmp/spm-build" --cache-path "$V3/_tmp/spm-cache" --config-path "$V3/_tmp/spm-config" --security-path "$V3/_tmp/spm-security")
TESTFLAGS=(--disable-xctest --enable-swift-testing -Xswiftc -F -Xswiftc "$CLTF" -Xlinker -F -Xlinker "$CLTF" -Xlinker -rpath -Xlinker "$CLTF" -Xlinker -rpath -Xlinker "$CLTL")
cd "$V3" || exit 1
