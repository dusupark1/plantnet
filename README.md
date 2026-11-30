# PlantNet

A Flutter Android, iOS, and Windows app that identifies a plant from a photo with the Pl@ntNet API. Windows uses the file picker; taking a photo with the camera is available on Android and iOS.

## Run

1. Create an API key at [my.plantnet.org](https://my.plantnet.org/).
2. From this directory, run `flutter pub get` and `flutter run`.
3. Paste the API key in the app, choose a photo or take one, choose the plant organ (or leave it on automatic), and tap **Identify plant**.

The app submits one JPEG/PNG image to `POST https://my-api.plantnet.org/v2/identify/all` as multipart form data. The results show up to five likely species, common names when available, and Pl@ntNet confidence scores.

The project bundles `assets/KPNI.csv` and looks up each result's Korean recommended name using the scientific name. The CSV is loaded locally, so Korean names are available without another network request. If no matching KPNI entry exists, the app says so and still shows Pl@ntNet's common name when available.

## API key and attribution

The key is entered at runtime and is kept only in memory for the current app session. This direct mobile-to-API setup exposes the key in device traffic and can consume its quota. For a public release, put the API call behind a server you control and keep the key on that server.

The app includes the required Pl@ntNet API acknowledgment. Identification scores are suggestions, not a guarantee of species identity.

API docs: [Single-species identification](https://my.plantnet.org/doc/api/identify) · [API terms](https://my.plantnet.org/terms_of_use)
