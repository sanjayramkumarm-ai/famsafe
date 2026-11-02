# FamSafe

FamSafe is a family safety app built with Flutter and Node.js. Family members can share their live location, send SOS alerts to trusted contacts and track journeys.

## Features

- **Live map:** share your location with your family and see members on a map.
- **Family management:** create a family or join one with an invite code. Roles: owner, admin and member. Each member controls their own location-sharing consent.
- **Invitations:** codes with an expiry time and a usage limit, which owners can revoke.
- **Trusted contacts and SOS:** choose who receives your SOS alert and live location.
- **Journey tracking:** share a trip and check in until you arrive.
- **Account and settings:** edit profile, profile photo, change password, notification preferences, location permissions and app lock.
- **Authentication:** JWT access and refresh tokens, stored securely on the device.

FamSafe does not call the police. In an emergency, call your local emergency number (112 in India) yourself.

## Project structure

    famsafe/
      mobile/   Flutter app (Dart)
      server/   Node.js + Express + MongoDB API
      docs/     Project documents
      dev.ps1   Starts the USB tunnel and the app (Windows)

## Requirements

- Flutter SDK and Android SDK
- Node.js and npm
- A MongoDB database (local or Atlas)
- An Android phone with USB debugging on

## Setup

### 1. Server

    cd server
    npm install
    npm start

Create `server/.env` with your own values (database URL, JWT secrets, SMS keys). Never commit `.env`. The API runs on port 4000.

### 2. Mobile app

    cd mobile
    flutter pub get
    flutter analyze

### 3. Run on a phone over USB

    powershell -ExecutionPolicy Bypass -File .\dev.ps1

`dev.ps1` creates the USB tunnel (`adb reverse tcp:4000 tcp:4000`) and launches the app.

## Security notes

- Keep real keys only in `server/.env`, which is git-ignored.
- Invite codes are shown in full only once, when they are created.
- Passwords are hashed on the server.

## Status

In active development. Planned: Privacy and Security screens, Help and Support, data deletion requests, and more family features.

## Author

Sanjay