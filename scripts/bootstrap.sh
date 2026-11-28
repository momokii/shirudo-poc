#!/usr/bin/env bash
# Clone the pinned upstream checkout used by the lab.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_cmd git
ensure_checkout
log "upstream checkout: $(upstream_head)"
log "bootstrap complete; the container stages the kernel artifact when it boots a VM"
