# Firebase Integration

This project uses **Firebase Realtime Database** to store sensor readings received from the ESP32.

## Data Collected

- Temperature (°C) – DS18B20
- X-axis vibration RMS
- Y-axis vibration RMS
- Z-axis vibration RMS
- Total vibration RMS
- Vibration peak-to-peak value
- Reading number
- Timestamp

## Data Flow

ESP32 → Wi-Fi → Firebase Realtime Database → Flutter Mobile Application

## Configuration

The Firebase database URL is configured in the ESP32 firmware.

To run the project, configure your own Firebase project and update the required Firebase settings in the ESP32 and Flutter application.

**Security:** Do not publish private credentials, service-account keys, or authentication tokens. Configure appropriate Firebase Realtime Database security rules.
