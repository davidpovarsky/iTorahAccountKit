# Changes

## 2026-12-27 · A shorter "Connect agents" screen

The screen listed four device services first, with technical names and full addresses, and the apps
were folded away as extra servers. The owner asked to remove the technical details and spare screens.
It now shows one row for all apps (once its address is active), a row per app and the connected
agents. Shortcuts, location, notifications, transport and the rest are folded under "more". Rows show
a name, a symbol of its own and a copy button; the address is copied, not displayed.
Do not break: every address the account returns appears exactly once, and none is invented. Agent
names use the app's visible name for old and new keys. Covered by
`testConnectionScreenShowsAppsFirstAndLosesNothing`.
This branch also joins the newest account screens (fix/07-connection-revoke-4460) with the native
product names, so neither is lost.

## 2026-12-27 · Native MCP discovery

The hub lacked the new product names and any fallback for an activated deployment. Normalize
the existing account catalog and deduplicate renamed aliases while retaining the server's actual
URL and the independent Lorvex Cloud route. The build may provide an ITorahMCPRegisteredHosts
array for offline fallback only once those OAuth routes have been activated. Never advertise
unregistered hosts, change consent or move the existing connection controls.

## 2026-12-27 • Managed device credentials

The native bridge previously sent a device label with an account session. ITorahEnrolledHost now signs enrollment and lease challenges with an installation-scoped Keychain key so the authority can verify possession. Preserve live account and scene checks, TLS origin, redirect refusal and existing account storage. No UI, signing or entitlement changes.

The authority binds enrollment to a signed-in session. A profile key alone could outlive logout and then fail enrollment on a new login. Scope the Keychain lookup to that login and refuse session drift before the first lease too. Reopening a revoked host without a fresh login must keep the revoked identity.

## 2026-12-27 · Transient profile failures

A 503, 408 or 429 carrying an authentication error could delete a saved login.
Give transient HTTP status precedence over the body. Preserve logout on a real 401.

## 2026-12-27 · Stale shared sessions

A cached store could restore a signed-out account, drop another app's added row or
delete a newer login. Re-read the snapshot before mutations and check selection
or target token. Remove the exact login locally before awaiting remote logout.
Keep unrelated rows and the legacy verified-subject correction. Separate processes
can still race between a Keychain read and write.

## 2026-12-27 · Unavailable shared Keychain

Read errors looked like missing sessions and failed writes looked successful.
Propagate vault failures, only try a legacy read on item absence and never retry
a failed grouped write without its group. Publish a login or switch only after
saving. Keep failed logout and 401 removals in memory by exact token and retry
on reload without deleting a replacement login. Preserve the v1 format and accessibility.

## 2026-12-27 · Stale provider responses

A wrong callback could replace a login despite a state in the requested redirect.
Require that state exactly once before consuming the attempt. Preserve broker
redirects without an app state. Disconnect now invalidates outstanding OAuth
work for that provider and earlier provider lists cannot undo a newer refresh.

## 2026-12-27 · Reflected credentials

Raw diagnostics could expose request credentials through public errors and
localized descriptions. Fall back to existing generic details for exact echoes
of bearer tokens, passwords, identity tokens, push keys or API tokens. Preserve
normal error codes and localized templates.

## 2026-12-27 · Logout after a shared account change

A corrected legacy subject could prevent logout, and a shared switch could leave a
401-rejected login saved. Remove by the original token after reloading and send
explicit logout for that token even if replaced. Preserve any newer login and selection.

## 2026-12-27 · Native Apple disconnect

A late native Apple link could replace the login after disconnect. Identify Apple
when starting authentication so disconnect invalidates its pending response.
Keep unrelated providers independent and retain the linked-subject check.

## 2026-12-27 · Account lists and provider links after a shared switch

Another app could switch accounts while the old account's devices, connections
or providers were loading, or sign out before a link started. Recheck the shared
selection before publishing those results or confirming a link without a token,
even after a failed refresh. Preserve signed-out discovery and revocation ordering.
