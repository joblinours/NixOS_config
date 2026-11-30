# Adresses PCI des GPU pour PRIME offload (modules/nvidia.nix).
# Générées par scripts/install.sh (lspci) le 2026-11-14 — à committer.
{
  lucas.nvidia.prime = {
    nvidiaBusId = "PCI:1:0:0";
    intelBusId = "PCI:0:2:0";
    amdgpuBusId = null;
  };
}
