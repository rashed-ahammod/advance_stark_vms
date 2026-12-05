# Stark Group VMS — client

The Flutter client for the Stark Group vehicle management system: the fleet, its
drivers, their documents, maintenance, and who has had which vehicle. It talks
to the Spring Boot backend in `../backend`, whose endpoints and refusals are
described in [`../backend/API.md`](../backend/API.md).

It builds for Android, iOS, Windows, macOS, Linux and the web from the same
source. The web build is the one that gets deployed.

## Running it

```
flutter pub get
flutter run
```

That points at `http://localhost:9001/api`, which is the backend's own default.
Against another server:

```
flutter run --dart-define=API_BASE_URL=https://stark-vms-api-0uaz.onrender.com/api
```

The base URL is a compile-time constant, not a file read at startup: a release
build cannot be pointed at the wrong server by editing an asset next to it.
Everything else about it is in [`lib/config/api_config.dart`](lib/config/api_config.dart).

## Tests

```
flutter analyze
flutter test
```

Tests that need a real backend are tagged `live` and skipped unless it is
running and `VMS_LIVE=1` is set. They create what they need and remove it
again:

```
VMS_LIVE=1 flutter test --tags live
```

## Deploying the web build to Netlify

`../netlify.toml` describes the whole deployment, so there is no build form to
fill in and get wrong. Netlify's build image carries no Flutter, so the build
fetches a pinned one; the version is `FLUTTER_VERSION` in that file and should
move together with the SDK this app is developed against.

1. Netlify → **Add new site** → **Import an existing project**, pick this
   repository. It reads `netlify.toml` and needs nothing else from the form:
   base directory, publish directory and build command all come from the file.
2. Set `API_BASE_URL` for the site, under **Site configuration → Environment
   variables**, if the backend is not at the address in `netlify.toml`. It is
   read at build time, so changing it needs a redeploy to take effect.
3. Deploy, then take the site's address and give it to the backend as
   `CORS_ALLOWED_ORIGINS` — until that is set to the real origin the browser
   refuses every request the app makes, before the server ever sees one:

   ```
   https://stark-vms.netlify.app,https://*--stark-vms.netlify.app
   ```

   The second entry covers Netlify's deploy previews, which each arrive from
   their own subdomain. The backend matches these as patterns.

A deploy can also be made by hand from a local build, which is useful for
checking something without a commit:

```
flutter build web --release --dart-define=API_BASE_URL=https://stark-vms-api-0uaz.onrender.com/api
netlify deploy --dir=build/web --prod
```

### What the configuration is actually for

- **The SPA rewrite.** Every path is served `index.html` with status `200`. The
  app routes within one page, so without this a reload of anything but the
  first screen is a 404 from Netlify, which the app never gets a chance to
  answer. Status `200` rather than a redirect, because the address bar has to
  keep the route the app is about to read.
- **The cache headers.** `assets/` and `canvaskit/` carry content hashes and are
  kept for a year; `index.html` and the service worker are not cached, or a
  reader keeps loading yesterday's app after a deploy.
- **The first paint.** `web/index.html` draws a spinner and the app's name
  before any Dart has loaded. On a cold cache the engine is several megabytes,
  and the alternative is a white rectangle that gives no sign the page is
  working. It is removed on the engine's first painted frame, and can never
  outlive the app it covers.

### Saving files in a browser

The browser is the one platform where saving a file does not mean a dialog. A
Chromium-based browser is asked for its own save dialog, so the reader picks the
folder and the name as they do everywhere else. Firefox and Safari have no such
dialog, so the file is downloaded and the app says where it went rather than
going quiet — the detail is in
[`lib/repositories/save_behaviour_web.dart`](lib/repositories/save_behaviour_web.dart).

### Waking a sleeping backend

On a free hosting tier the backend stops after a quarter of an hour idle and
takes the better part of a minute to start again. The client's connect timeout
is 90 seconds for that reason, and the first request of the morning is slow
rather than failed.
