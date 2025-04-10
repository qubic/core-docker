#!/usr/bin/env bash
set -e

# Default values
VM_NAME="Qubic"
VRDE_PORT=5000
HEADLESS=""

# Parse command-line flags
while [[ $# -gt 0 ]]; do
  key="$1"
  case $key in
    --epoch)
      EPOCH_NUMBER="$2"
      shift 2
      ;;
    --vhd)
      QUBIC_VHD="$2"
      shift 2
      ;;
    --port)
      PORT="$2"
      shift 2
      ;;
    --memory)
      MEMORY_MB="$2"
      shift 2
      ;;
    --cpus)
      CPUS="$2"
      shift 2
      ;;
    --epzip)
      EP_ZIP="$2"
      shift 2
      ;;
    --efi)
      QUBIC_EFI="$2"
      shift 2
      ;;
    --spectrum)
      SPECTRUM_000="$2"
      shift 2
      ;;
    --headless)
      HEADLESS="1"
      shift 1
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
done

# Validate required flags
if [[ -z "$EPOCH_NUMBER" || -z "$QUBIC_VHD" || -z "$PORT" || -z "$MEMORY_MB" || -z "$CPUS" ]]; then
  echo "ERROR: Missing required flags. Usage: $0 --epoch <EPOCH_NUMBER> --vhd <QUBIC_VHD> --port <PORT> --memory <MEMORY_MB> --cpus <CPUS> [--epzip <EpXXX.zip>] [--efi <Qubic.efi>] [--spectrum <spectrum.000>] [--headless]"
  exit 1
fi

# Display summary
echo "=================== LAUNCH QUBIC ON HOST ==================="
echo " EPOCH_NUMBER       = $EPOCH_NUMBER"
echo " QUBIC_VHD          = $QUBIC_VHD"
echo " PORT               = $PORT"
echo " MEMORY_MB          = $MEMORY_MB"
echo " CPUS               = $CPUS"
echo " EP_ZIP             = ${EP_ZIP:-<none>}"
echo " QUBIC_EFI          = ${QUBIC_EFI:-<none>}"
echo " SPECTRUM_000       = ${SPECTRUM_000:-<none>}"
echo " HEADLESS           = ${HEADLESS:-<not set>}"
echo "============================================================"

# Check if prepare_vhd.sh exists and is executable
if [[ ! -x "./prepare_vhd.sh" ]]; then
  echo "ERROR: prepare_vhd.sh not found or not executable in current directory."
  exit 1
fi

# Prepare the VHD
echo "Running prepare_vhd.sh..."
./prepare_vhd.sh \
  --epoch "$EPOCH_NUMBER" \
  --vhd "$QUBIC_VHD" \
  ${EP_ZIP:+ --epzip "$EP_ZIP"} \
  ${QUBIC_EFI:+ --efi "$QUBIC_EFI"} \
  ${SPECTRUM_000:+ --spectrum "$SPECTRUM_000"}

# Remove existing VM if it exists
VBoxManage unregistervm "$VM_NAME" --delete 2>/dev/null || true

# Create a new VM
VBoxManage createvm --name "$VM_NAME" --ostype "Other_64" --register

# Configure VM settings
VBoxManage modifyvm "$VM_NAME" \
  --memory "$MEMORY_MB" \
  --cpus "$CPUS" \
  --firmware efi \
  --nic1 nat \
  --nictype1 virtio

# Set up NAT port forwarding for Qubic port
VBoxManage modifyvm "$VM_NAME" \
  --natpf1 "qubic-port,tcp,,${PORT},,${PORT}"

# Enable VRDE (RDP) for both modes (available if needed)
VBoxManage modifyvm "$VM_NAME" \
  --vrde on \
  --vrdeaddress 0.0.0.0 \
  --vrdeport "$VRDE_PORT" \
  --vrdeauthtype null

# Add storage controller and attach VHD
VBoxManage storagectl "$VM_NAME" --name "IDE Controller" --add ide
VBoxManage storageattach "$VM_NAME" \
  --storagectl "IDE Controller" \
  --port 0 \
  --device 0 \
  --type hdd \
  --medium "$QUBIC_VHD"

# Start the VM based on mode
if [[ -n "$HEADLESS" ]]; then
  echo "Starting VM in headless mode (RDP available on port $VRDE_PORT)..."
  VBoxManage startvm "$VM_NAME" --type headless
else
  echo "Starting VM in GUI mode..."
  VBoxManage startvm "$VM_NAME" --type gui
fi

echo "VM '$VM_NAME' started successfully."
