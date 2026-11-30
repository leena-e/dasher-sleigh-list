# 🛷 Santa's Sleigh List

A small React app used in the **North Pole Cloud Capstone**.
It is a to-do list for Santa's elves: which gifts are already loaded on the sleigh?

**Course site:** https://varoonsahgal.github.io/north-pole-capstone/

## What's in the box

| Path | What it is |
| --- | --- |
| `src/` | The React app (built with Vite) |
| `src/config.js` | The only file you need to edit: API URL, banner text, team name |
| `docker/nginx.conf` | nginx config. The app listens on **port 3000** and answers `/health` |
| `docker/40-elf.sh` | Runs when a container starts. Writes `elf.json` so the page can show *which* container answered |
| `data/wishlist.json` | Gift data you will serve from S3 through Lambda + API Gateway (Capstone 2) |

There is **no Dockerfile** here on purpose. Writing it is part of your mission.

## Run it without Docker (optional)

```bash
npm install
npm run dev      # http://localhost:3000
```

## How the app decides where gifts come from

- `API_URL` in `src/config.js` is empty → the app shows built-in sample gifts.
- `API_URL` is set → the app calls that URL with `GET` and expects a JSON array like `data/wishlist.json`.

If the call fails, the app shows a red box with the reason. Your browser's DevTools will tell you the rest.
