# yomiko-share – share page for Yomiko links

A tiny static page. It turns `https://your-site/yomiko/t?...` (title) and `https://your-site/yomiko/r?u=...` (repository) links into `yomiko://` deep links, and tells people without the app how to get it (AltStore).

## Install
```bash
sudo mkdir -p /var/www/yomiko
sudo cp index.html app.js style.css yomiko.png /var/www/yomiko/
# edit CONFIG (AltStore source URL, releases URL) at the top of app.js
sudo nano /var/www/yomiko/app.js
```
Paste `nginx-yomiko-share.conf` into the `server { }` block of your site, then:
```bash
sudo nginx -t && sudo systemctl reload nginx
```
Open `https://your-site/yomiko/` – you should see the landing page.

## Use in the app
*Settings → Library → Sharing* → enter `https://your-site/yomiko` (no trailing slash needed).
After that, **Share link** in a title's ⋯ menu and in a repository's long-press menu produce links like:

* `https://your-site/yomiko/t?s=<source>&u=<title>&n=<name>&k=manga&r=<repo>`
* `https://your-site/yomiko/r?u=<repository index url>`

Opening one on an iPhone redirects to `yomiko://…`. If the source isn't installed Yomiko adds the repository from the link (when present) and tells the user to install the source. Titles from Suwayomi sources only work for people connected to the same server.

Notes: custom-scheme redirects work in Safari; some in-app browsers block them – tap *Open in Yomiko*. The page has no server-side code, stores nothing and escapes everything it displays.
