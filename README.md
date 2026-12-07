# Tiwee

**Tiwee** is an IPTV player developed for Android and iOS devices using the Flutter framework. With Tiwee, you can watch channels from all over the world, filtering them by country or category.

## Features
- **Global Access**: Watch live TV channels from across the globe.
- **Filter Options**: Easily filter channels by country or category.
- **Modern UI**: A sleek, user-friendly interface inspired by contemporary design principles.
- **Hub navigation**: Home is the hub: the channel cards plus shortcuts to All channels, Saved, Playlists, Add playlist and Settings (Saved and Playlists show their counts). The shortcuts are a column right of the cards in windows 600 px wide or more (tablets, desktop, TV and most phones held sideways), and a scrolling row above them in narrower windows (phones held upright). Other screens open on top of Home and Back returns to it; on Home, Back asks once more before exiting. There is no rail, bottom bar or side menu: a shared top bar (logo, page title, notifications bell and a round menu button; below 600 px it drops the Tiwee name and page actions such as Clear all become icon buttons, so the title fits) opens the app drawer (Home, Saved, Playlists, Add playlist, Parental control, Sleep timer, Settings) at every screen size. Choosing Home, Saved, Playlists or Settings there goes back to Home and opens that page; Back or a tap outside closes the drawer. Full keyboard / D-pad navigation throughout (arrows reach every card, shortcut and top-bar button).
- **API Integration**: Utilizes the [IPTV-org API](https://github.com/iptv-org/api) for a vast and up-to-date selection of channels.
- **Custom Playlists**: Add your own M3U/M3U8 playlists by URL or Xtream Codes server (with optional secure logins and custom User-Agent) and browse their live channels by group. Add one with Add playlist in the drawer or on Home and manage them under Playlists; each one gets its own card on the home screen.
- **Video Playback**: Video playback uses [better_player](https://pub.dev/packages/better_player), which targets Android, iOS, macOS, Windows and web; Tiwee currently ships Android and iOS builds only.

## Technology Stack
- **Frontend**: Flutter
- **Backend**: IPTV-org API
## UI Inspiration
Design inspired by: [Mohammad Reza Farahzad](https://dribbble.com/shots/14754204-IPTVify-App-Ui-Design)

## Video Demo
[Watch the video demo](https://user-images.githubusercontent.com/32876834/186907325-03c3055b-5691-4af2-a8b7-f77dae5c699c.mp4)

## Getting Started
### Prerequisites
- Flutter SDK (Flutter 3.47 or newer)
- JDK 21 (required to build Android: better_player_android is compiled for Java 21)
- Android Studio or Xcode

### Installation
1. Clone the repository:
   ```bash
   git clone https://github.com/neffex97/tiwee.git
   ```
2. Navigate to the project directory:
   ```bash
   cd tiwee
   ```
3. Install dependencies:
   ```bash
   flutter pub get
   ```
4. Run the app:
   ```bash
   flutter run
   ```

## Contribute
We welcome contributions to enhance Tiwee. If you have ideas or improvements, feel free to fork the repository, make your changes, and submit a pull request. Your contributions are highly appreciated!

## Screenshots
![Screenshot 1](https://user-images.githubusercontent.com/32876834/153373110-119ef7bd-1bda-4aae-afaf-1f435d6f386b.jpg)
![Screenshot 2](https://user-images.githubusercontent.com/32876834/153373189-b8a72ad2-ed9d-453a-b696-8480122b8f3f.jpg)
![Screenshot 3](https://user-images.githubusercontent.com/32876834/153373193-075057b0-f999-4b5a-bf62-76f863568f6a.jpg)
![Screenshot 4](https://user-images.githubusercontent.com/32876834/153373204-c698775f-346e-4224-9e12-c84a6217eff6.jpg)
![Screenshot 5](https://user-images.githubusercontent.com/32876834/153373209-8b7517c3-15e6-4950-baba-306bace20138.jpg)



