# bazzite

Bazzite deck-nvidia with two resume-latency patches:

1. **NetworkManager (`nm-keep-wowlan-on-wake.patch`)**: keeps a Wake-on-WLAN wifi connection up across suspend. Stock NetworkManager unmanages any device with Wake-on-LAN/WLAN armed as soon as the system wakes, then reconnects it from scratch (~7 s drop). With the patch, a device that is still activated at wake keeps its connection and just renews DHCP. Anything else takes the stock path.
2. **`kmod-xone` (`xone-async-resume.patch`)**: moves `xone_dongle_resume()`'s `1500 ms` + `1000 ms` radio wake delays onto a cancellable workqueue item instead of blocking synchronous USB PM resume (dropping kernel device resume from ~2.7 s to ~0.17 s, with clean cancellation on rapid re-suspend/disconnect).

The image builds the exact Fedora NetworkManager and `kmod-xone` versions for the kernel the current Bazzite stable ships, so it follows Bazzite releases on its own. CI checks the base every 6 hours and only rebuilds when it changed. Images are signed with `cosign.pub`.

Switching to it takes two steps, because the trust config ships inside the image:

```
sudo bootc switch ghcr.io/jaklans/bazzite-deck-nvidia:latest   # unverified, once
# reboot
sudo rpm-ostree rebase ostree-image-signed:docker://ghcr.io/jaklans/bazzite-deck-nvidia:latest
# reboot
```

Updates then come through the normal Bazzite update path. Back to stock is `rpm-ostree rebase ostree-image-signed:docker://ghcr.io/ublue-os/bazzite-deck-nvidia:stable`.

Steam's OS update channel picker still rebases to stock ublue-os images, which drops the patch.
