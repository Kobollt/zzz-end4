# Tab Sleep · 0.2.0

A standalone, Firefox-only WebExtension prototype. It is not part of Custom New Tab
and does not touch the Firefox theme, userChrome or existing preferences.

## Behavior
- Off by default. Turn it on in the extension's options (toolbar button or
  `about:addons` → Extensions → Tab Sleep → Options).
- Default 20 minutes; available 10, 20, 30 and 60 minute intervals.
- Firefox's native `browser.tabs.discard()` releases eligible background tabs,
  without closing/moving/hiding them. Selecting the tab restores the page.
- A one-minute alarm, at most four attempted tabs per scan; an old tab must be
  observed eligible for the full selected interval. Enable, change delay, pause,
  resume and new browser session start a fresh grace period. Browser scheduling
  and refusal can extend the wait.
- Pause for 30 minutes or resume immediately; disabling removes the alarm and
  does not force any already-sleeping page to reload.
- Ignores active tabs in **every** normal window, pinned, highlighted, audible,
  browser-muted, loading, attention, hidden, split-view, private, already
  discarded and native non-auto-discardable tabs.
- Right-click a tab → “Keep awake until Firefox closes” is a per-session
  extension exception (not a change to native Firefox memory-pressure behavior).
  Unchecking starts eligibility anew. Tab IDs and temporary observations remain
  in `storage.session`; only settings are kept locally across browser restarts.
- Permanent website exceptions: type a domain/paste an HTTP(S) URL, choose
  from currently open websites, or right-click a website tab → “Always keep
  this site awake”. The list matches the domain itself and its actual subdomains,
  never a suffix impostor (e.g. `notexample.com` or `example.com.evil.test`).
  IPs and localhost match exactly. Removing a rule permits sleeping after a
  fresh grace interval. A hostname is stored, not the original URL/path/query.
- Website matching needs an **optional** Firefox `tabs` permission. Press
  “Allow tab addresses” on the options page to see the native permission prompt.
  This permits address/title metadata, not content access; the extension uses
  only hostnames. No new permission is granted by installing/updating 0.2.
  If access is denied or revoked with a nonempty exception list, automatic
  sleeping is safely suspended until you grant access or remove all exceptions.
  Revoking access never deletes your exception list.
- In an upgrade from 0.1, the selected timer, enable/disable and pause state
  remain unchanged; the website list starts empty.

## Important limits
A native discard reloads the document on return. Firefox does not expose a
WebExtension-only signal for *all* unsaved forms, silent video, uploads, calls or
other background work. This extension deliberately does not inject scripts into
pages or request all-site access, so users should protect important tabs before
enabling. The warning appears in settings. Native Firefox memory-pressure
unloading is separate. Native state is rechecked immediately before discard;
no WebExtension API can make every field check and discard an atomic operation.

## Privacy and permissions
Required permissions remain only `alarms`, `storage`, and `menus`.
Optional `tabs` is requested only from the user's direct settings-button
gesture; no host permissions, content scripts, page content, telemetry,
network requests, history API, or storing URLs/title/path/query/credentials.
When matching configured exceptions, the URL is reduced to its hostname in
memory and discarded; the dropdown of open websites is likewise transient.
Only user-selected canonical hostnames are persisted as settings.
Private browsing is disabled in the manifest. Gecko data collection declaration:
`none`. No external libraries or runtime dependencies.

## Locally build and test
Source files are under `extension/`.

```bash
node --test tests/policy.test.js
python3 build.py
```

The generated `tab-sleep-0.2.0-unsigned.zip` contains only runtime extension
sources, no test shims, profile data or signing information. To run temporarily,
open Firefox `about:debugging#/runtime/this-firefox`, choose Load Temporary Add-on
and select the archive or extension manifest. Use an isolated profile for QA.
For permanent installation in ordinary Firefox, Mozilla must sign the package;
an unlisted/self-distributed signed XPI is enough. Never disable browser signature
checks. See https://extensionworkshop.com/documentation/publish/self-distribution/.

On Arch Linux, native QA (requires Firefox, bubblewrap, Node/Python and private
PipeWire tools):

```bash
# Fresh profile; optional path runs the signed v0.1→0.2 upgrade too
bash tests/run-native.sh [path/to/signed-0.1.0.xpi]
```

The native runner creates a new headless profile, separate network namespace
(loopback synthetic HTTP only), temporary home, private D-Bus/PipeWire null sink,
and temporary extension install. It adds a clock shim *only in the disposable
test copy* to accelerate the delay so a human need not wait 20+ minutes; actual
browser alarms, tabs.discard, media detection, tab status, restoration and options
controls still execute in Firefox. Local .test hostnames exercise domain boundaries.
The runner also triggers the real optional-permission request from the top-level
options page and accepts/denies it in the isolated browser. No user browser,
bookmarks, actual websites or real media.
The policy tests use a deterministic fake clock. Test logs are synthetic.

Official API references:
- https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/API/tabs/discard
- https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/API/tabs/Tab
- https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/API/alarms
- https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/API/storage/session

Optional permission references:
- https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/manifest.json/optional_permissions
- https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/API/permissions/request
- https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/API/permissions/onRemoved
