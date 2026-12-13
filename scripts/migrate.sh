#!/bin/bash
# Migrate files from old laptop to new laptop via croc + 7z
# Usage (on OLD laptop): ./scripts/migrate.sh
#
# On the NEW laptop, manually run:
#   croc <code> --yes --out - | 7z x -si -aoa

set -e

ARCHIVE="/tmp/migration-$(date +%Y%m%d-%H%M%S).7z"
ITEMS=(Documents .config/floorp .ssh .gnupg)

echo "=== Migration Packer ==="
echo ""

paths=()
for item in "${ITEMS[@]}"; do
    # One expansion for the check and the archive argument: `~` and $HOME can
    # disagree (HOME overridden in a container/service context).
    path="$HOME/$item"
    if [ -d "$path" ]; then
        echo "  [✓] ~/$item"
        paths+=("$path")
    else
        echo "  [ ] ~/$item (not found)"
    fi
done

echo ""
echo "[*] Creating 7z archive..."
if (( ${#paths[@]} == 0 )); then
    echo "[-] Nothing to pack"
    exit 1
fi
if ! 7z a -mx=3 "$ARCHIVE" "${paths[@]}" >/dev/null; then
    echo "[-] Failed to create archive"
    exit 1
fi

SIZE=$(du -h "$ARCHIVE" | cut -f1)
echo "[+] Archive created: $ARCHIVE ($SIZE)"

echo ""
echo "[*] Sending via croc..."
if croc send "$ARCHIVE"; then
    echo ""
    echo "[+] Transfer verified — file was received."
else
    echo ""
    echo "[-] Transfer failed or was interrupted."
    exit 1
fi

rm -f "$ARCHIVE"

echo ""
echo "=== Migration complete ==="
echo ""
echo "To verify, on the new laptop run in ~/:"
echo ""
echo "  croc <code> --yes --out - | 7z x -si -aoa"
echo ""
echo "This will extract Documents/, .config/floorp/, .ssh/, .gnupg/"
echo "into your home directory."
