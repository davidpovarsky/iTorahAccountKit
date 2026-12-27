# Changes

## 2026-12-27 · Native MCP discovery

The hub lacked the new product names and any fallback for an activated deployment. Normalize
the existing account catalog and deduplicate renamed aliases while retaining the server's actual
URL and the independent Lorvex Cloud route. The build may provide an ITorahMCPRegisteredHosts
array for offline fallback only once those OAuth routes have been activated. Never advertise
unregistered hosts, change consent or move the existing connection controls.
