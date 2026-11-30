let
  oses = import ./oses.nix;
in
{
  # Minimum macOS for the packages only the `hdr` flavor builds (MoltenVK,
  # shaderc, libplacebo and mpv). mpv's macOS Vulkan context is written in
  # Swift, and 12.0 keeps Swift concurrency in the OS rather than back-deployed.
  macosMinVersion = "12.0";

  # Minimum iOS for the `hdr` flavor, matching the Flutter player's Podfile
  # floor. iOS 15 links cleanly and stays on the texture path at runtime;
  # iOS 16+ enables EDR on the CAMetalLayer.
  iosMinVersion = "15.0";

  minVersionForOs =
    os:
    if os == oses.macos then
      "12.0"
    else if os == oses.ios || os == oses.iossimulator then
      "15.0"
    else
      abort "hdr: os ${os} is not supported";
}
