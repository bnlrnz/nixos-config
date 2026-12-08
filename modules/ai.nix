# /etc/nixos/configuration.nix
{ config, pkgs, ... }:

{
  # Enable GPU acceleration and AMD graphics driver
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  hardware.amdgpu.opencl.enable = true;

  # No early KMS: amdgpu is autoloaded by udev after switch-root (see
  # hosts/nix/hardware-configuration.nix). Wayland/Hyprland uses the kernel
  # driver plus Mesa from hardware.graphics, so no services.xserver.videoDrivers
  # entry is needed (that option only selects the Xorg driver, and xserver is off).

  # Grant your user rights to access direct rendering nodes
  users.users.ben.extraGroups = [
    "video"
    "render"
    "docker"
  ];

  # System-wide ROCm execution context
  environment.sessionVariables = {
    # Targets the RDNA4 / gfx1201 target on RX 9070 XT
    HSA_OVERRIDE_GFX_VERSION = "12.0.1";
    # Mandatory for decent token/s throughput on llama-cpp ROCm
    GGML_CUDA_FORCE_MMQ = "ON";
    GGML_HIP_GRAPHS = "ON";
  };

  allowUnfreePackages = [ "lmstudio" ];

  # Packages
  environment.systemPackages = [
    pkgs.llama-cpp-rocm
    # CLI check tool to verify card detection
    pkgs.rocmPackages.rocminfo
    pkgs.rocmPackages.clr
  ];

  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      rocmPackages.hipblas
      rocmPackages.rocblas
      rocmPackages.clr
    ];
  };
}
