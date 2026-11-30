# mpv for the `hdr` flavor (macOS and iOS/iOS Simulator, video):
# - macOS: `vo=gpu-next` on Vulkan (`gpu-context=macvk`), rendered by libplacebo
#   on MoltenVK, with VideoToolbox (`videotoolbox-pl`) and Swift `mac_common`.
# - iOS / iOS Simulator: `vo=gpu-next` on Vulkan (`gpu-context=moltenvk`,
#   taking a `CAMetalLayer *` via `--wid`), rendered by libplacebo on MoltenVK,
#   with VideoToolbox (`videotoolbox-pl`) and AudioUnit audio.
#
# Both targets keep the OpenGL render API path enabled as fallback (`gl-cocoa`
# + `videotoolbox-gl` on macOS, `ios-gl` on iOS).
{
  pkgs ? import ../../utils/default/pkgs.nix,
  os ? import ../../utils/default/os.nix,
  arch ? pkgs.callPackage ../../utils/default/arch.nix { },
  variant ? import ../../utils/default/variant.nix,
}:

let
  name = "mpv";
  packageLock = (import ../../../packages.lock.nix).mpvHdr;
  inherit (packageLock) version;

  flavors = import ../../utils/constants/flavors.nix;
  variants = import ../../utils/constants/variants.nix;
  oses = import ../../utils/constants/oses.nix;
  archs = import ../../utils/constants/archs.nix;
  hdr = import ../../utils/constants/hdr.nix;
  flavor = flavors.hdr;
  isMacos = os == oses.macos;
  isIos = os == oses.ios || os == oses.iossimulator;
  callPackage = pkgs.lib.callPackageWith {
    inherit
      pkgs
      os
      arch
      variant
      flavor
      ;
  };
  nativeFile = callPackage ../../utils/native-file/default.nix { };
  crossFile = callPackage ../../utils/cross-file/default.nix {
    minVersion = hdr.minVersionForOs os;
  };
  xctoolchainLipo = callPackage ../../utils/xctoolchain/lipo.nix { };
  xctoolchainInstallNameTool = callPackage ../../utils/xctoolchain/install-name-tool.nix { };
  xctoolchainOtool = callPackage ../../utils/xctoolchain/otool.nix { };
  xctoolchainXcrun = callPackage ../../utils/xctoolchain/xcrun.nix { };
  ffmpeg = callPackage ../mk-pkg-ffmpeg/default.nix { };
  uchardet = callPackage ../mk-pkg-uchardet/default.nix { };
  libass = callPackage ../mk-pkg-libass/default.nix { };
  libplacebo = callPackage ../mk-pkg-libplacebo/default.nix { };
  moltenvk = callPackage ../mk-pkg-moltenvk/default.nix { };
  shaderc = callPackage ../mk-pkg-shaderc/default.nix { };

  swiftTarget =
    (
      if arch == archs.arm64 then
        "arm64"
      else if arch == archs.amd64 then
        "x86_64"
      else
        abort "Arch ${arch} is not supported"
    )
    + "-apple-macos${hdr.macosMinVersion}";

  # Keep `xcrun` off PATH on iOS so mpv's `TOOLS/macos-sdk-version.py` does not
  # query the macOS SDK and inject `-isysroot MacOSX.sdk` into iOS link flags.
  nativeBuildInputs = [
    pkgs.meson
    pkgs.ninja
    pkgs.pkg-config
    pkgs.python3
    xctoolchainLipo
    xctoolchainInstallNameTool
    xctoolchainOtool
  ] ++ pkgs.lib.optionals isMacos [ xctoolchainXcrun ];

  pname = import ../../utils/name/package.nix name;
  src = callPackage ../../utils/fetch-tarball/default.nix {
    name = "${pname}-source-${version}";
    inherit (packageLock) url sha256;
  };
  # mpv-mac-wid-embed.patch: macOS `--wid` NSView embedding (`gpu-context=macvk`).
  # mpv-ios-moltenvk.patch: iOS `--wid` CAMetalLayer Vulkan context (`gpu-context=moltenvk`).
  patchedSource = pkgs.runCommand "${pname}-patched-source-${variant}-${flavor}-${version}" { } ''
    cp -r ${src} src
    chmod -R u+w src
    cd src
    patch -p1 <${../../../patches/mpv-mac-wid-embed.patch}
    patch -p1 <${../../../patches/mpv-ios-moltenvk.patch}
    cd -
    cp -r src $out
  '';
  fixedSource = callPackage ../../utils/patch-shebangs/default.nix {
    name = "${pname}-fixed-source-${variant}-${flavor}-${version}";
    src = patchedSource;
    inherit nativeBuildInputs;
  };
in

assert pkgs.lib.assertMsg (
  (isMacos || isIos) && variant == variants.video
) "the hdr flavor of mpv is Apple video (macOS/iOS) only";

pkgs.stdenvNoCC.mkDerivation {
  name = "${pname}-${os}-${arch}-${variant}-${flavor}-${version}";
  pname = pname;
  inherit version;
  src = fixedSource;
  dontUnpack = true;
  enableParallelBuilding = true;
  inherit nativeBuildInputs;
  buildInputs = [
    ffmpeg
    uchardet
    libass
    libplacebo
    moltenvk
    shaderc
  ];
  configurePhase = ''
    # swiftc writes its module cache under $HOME
    export HOME=$TMPDIR

    OPTIONS=(
      # every `auto` feature is disabled unless enabled below
      --auto-features=disabled

      # booleans
      -Dgpl=false # LGPL build, like video-default
      -Dcplayer=false # mpv CLI player
      -Dlibmpv=true # libmpv library
      -Dbuild-date=true # include compile timestamp in binary
      -Dtests=false
      -Dfuzzers=false

      # misc features
      -Dlua=disabled # Lua (a combo, not a feature)
      -Diconv=enabled # iconv
      -Duchardet=enabled # uchardet support
      -Dzlib=enabled # zlib

      # video output & hwaccel features common to macOS and iOS
      -Dgl=enabled # OpenGL context support
      -Dplain-gl=enabled # OpenGL without platform-specific code (render API)
      -Dvulkan=enabled # Vulkan context support (macvk on macOS, moltenvk on iOS)
      -Dvideotoolbox-pl=enabled # Videotoolbox with libplacebo
    )
  ''
  + pkgs.lib.optionalString isMacos ''
    OPTIONS+=(
      # audio output
      -Dcoreaudio=enabled

      # macOS video & hwaccel
      -Dcocoa=enabled
      -Dgl-cocoa=enabled
      -Dvideotoolbox-gl=enabled

      # macOS features
      -Dmacos-10-15-4-features=enabled
      -Dmacos-11-features=enabled
      -Dmacos-11-3-features=enabled
      -Dmacos-12-features=enabled
      -Dswift-build=enabled # mac_common.swift, needed by gpu-context=macvk
      "-Dswift-flags=-target ${swiftTarget} -module-cache-path $TMPDIR/swift-module-cache"
    )
  ''
  + pkgs.lib.optionalString isIos ''
    OPTIONS+=(
      # iOS audio output
      -Daudiounit=enabled

      # iOS OpenGL ES fallback interop
      -Dios-gl=enabled
    )
  ''
  + ''
    meson setup build $src \
      --native-file ${nativeFile} \
      --cross-file ${crossFile} \
      --prefix=$out \
      "''${OPTIONS[@]}" |
      tee configure.log
  '';
  buildPhase = ''
    meson compile -vC build
  '';
  installPhase = ''
    meson install -C build

    # The Swift link flags add an rpath to the Swift libraries of the Xcode
    # that built it. At runtime the OS copy in /usr/lib/swift is used.
    for lib in $out/lib/libmpv.*.dylib; do
      if [ ! -L $lib ]; then
        otool -l $lib | sed -n 's|^ *path \(.*\) (offset.*|\1|p' | while read rpath; do
          if [ "$rpath" != /usr/lib/swift ]; then
            install_name_tool -delete_rpath "$rpath" $lib
          fi
        done
      fi
    done

    # copy configure.log
    mkdir -p $out/share/mpv
    cp configure.log $out/share/mpv/
  '';
}
