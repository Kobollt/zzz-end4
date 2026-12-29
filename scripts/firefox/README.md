# ZZZ Firefox chrome

Optional browser UI theme, not installed into profiles automatically. Browser tabs use a permanently visible horizontal strip (including normal browser fullscreen; DOM video fullscreen remains native). Rounded controls, Inter interface type and the centered JetBrains Mono address field are adapted from the existing desktop Firefox layout. Only redundant context-menu separators are hidden; commands, site security and native tab controls remain available. Overflowing tabs use a soft scroll-edge fade rather than separators. Native tab hover previews show a captured thumbnail when Firefox allows it and wrap the title across up to three lines.

Install into **one explicitly chosen Firefox profile**:

```sh
python3 ~/.config/quickshell/zzz-end4/scripts/firefox/install.py /path/to/firefox/profile
```

Find the profile via Firefox `about:profiles`. The installer backs up its existing user.js and userChrome/userContent CSS, preserves existing styles and preferences, and adds only an owned import and appearance preference block. No browser process is restarted. Restart Firefox normally when convenient. An existing custom userChrome.css can still override the new theme.

The palette is regenerated atomically from the shell's desktop Matugen colors by `scripts/colors/applycolor.sh` only after opting in. It updates the shared generated palette file rather than altering profiles or web pages; Firefox loads its stylesheet and current palette on next start. No wallpaper, browser session, account, profile ID or browsing data is copied into the repository.

Run the disposable native Firefox comparison with `bash tests/firefox-style/run.sh /tmp/firefox-preview` (requires Firefox, Sway, bubblewrap and grim). The test isolates all browsing state and external network, uses synthetic tabs/sites and checks native browser-chrome and context-menu interactions.
