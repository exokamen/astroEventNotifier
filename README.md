# StarGAZER

**Star** **G**CN **A**lerts, **Z**enith **E**vents & **R**eminders

An astronomy calendar and real-time alert app for Android, covering everything from amateur-interest events (planet visibility, meteor showers, ISS passes) to professional-level observations (exoplanet transits, GRB/GW notices, space weather).

## Build Prerequisites

- Flutter stable (currently tested with 3.41.x)
- Android SDK
- Java 17+ for Gradle Android builds

Important: Android/Gradle plugin dependencies used by this app (including Firebase Crashlytics Gradle plugin 3.x) require a Java 17+ runtime to launch Gradle. Running Gradle with Java 11 will fail during dependency resolution.

### Local setup (macOS)

Use Android Studio bundled JDK (already Java 17+):

```bash
flutter config --jdk-dir "/Applications/Android Studio.app/Contents/jbr/Contents/Home"
```

Or export a Java 17+ runtime before running Gradle directly:

```bash
export JAVA_HOME="/path/to/jdk17_or_newer"
export PATH="$JAVA_HOME/bin:$PATH"
```

### CI setup (GitHub Actions)

Ensure Java 17+ is configured before Gradle steps:

```yaml
- uses: actions/setup-java@v4
  with:
    distribution: temurin
    java-version: '17'
```

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
