# Whether a flavor is built for a given os and variant. Every flavor is built
# everywhere except `hdr`, which exists for Apple video targets (macOS, iOS,
# and iOS Simulator).
{
  os,
  variant,
  flavor,
}:

let
  flavors = import ../constants/flavors.nix;
  oses = import ../constants/oses.nix;
  variants = import ../constants/variants.nix;
in

flavor != flavors.hdr
|| (
  variant == variants.video
  && (os == oses.macos || os == oses.ios || os == oses.iossimulator)
)
