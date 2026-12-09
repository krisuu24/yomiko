# yomiko-share – share page for Yomiko links

A tiny static page. It turns `https://your-site/yomiko/t?...` (title) and `https://your-site/yomiko/r?u=...` (repository) links into `yomiko://` deep links, and tells people without the app how to get it (AltStore).

## Install
Put the four files in the site's `yomiko` folder (here: `/home/public/STRONATB/TerazBedzie/yomiko/`):
```bash
cp index.html app.js style.css yomiko.png /home/public/STRONATB/TerazBedzie/yomiko/
chmod -R a+rX /home/public/STRONATB/TerazBedzie/yomiko      # nginx must be able to read them
# edit CONFIG (AltStore source URL, releases URL) at the top of app.js
nano /home/public/STRONATB/TerazBedzie/yomiko/app.js
```
Paste `nginx-yomiko-share.conf` into the `server { }` block of your site (its `root` is `/home/public/STRONATB/TerazBedzie`), then:
```bash
sudo nginx -t && sudo systemctl reload nginx
```
Open `https://your-site/yomiko/` – you should see the landing page. If you get 403, the nginx user (often `www-data`) cannot traverse `/home/public/...` – check `namei -l /home/public/STRONATB/TerazBedzie/yomiko/index.html` and give the directories `a+x`.

## Use in the app
*Settings → Library → Sharing* → enter `https://your-site/yomiko` (no trailing slash needed).
After that, **Share link** in a title's ⋯ menu and in a repository's long-press menu produce links like:

* `https://your-site/yomiko/t?s=<source>&u=<title>&n=<name>&k=manga&r=<repo>`
* `https://your-site/yomiko/r?u=<repository index url>`

Opening one on an iPhone or an Android phone redirects to `yomiko://…` (the Android app handles that scheme too). If the source isn't installed Yomiko adds the repository from the link (when present) and tells the user to install the source. Titles from Suwayomi sources only work for people connected to the same server.

Notes: custom-scheme redirects work in Safari; some in-app browsers block them – tap *Open in Yomiko*. The page has no server-side code, stores nothing and escapes everything it displays.
