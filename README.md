# Industrial Motor Predictive Maintenance System

An IoT-based motor condition monitoring prototype using ESP32, temperature and vibration sensors, Firebase Realtime Database, and a Flutter mobile application.

## 1. Project Overview

Industrial motors are widely used in manufacturing and industrial applications. Unexpected motor failures can lead to downtime, maintenance costs, and reduced productivity.

This project develops a monitoring system that collects motor temperature and vibration data and makes the readings available through a mobile application.

## 2. Objectives

- Monitor motor temperature continuously.
- Measure vibration using a three-axis accelerometer.
- Calculate vibration RMS and peak-to-peak values.
- Transmit sensor readings to Firebase using Wi-Fi.
- Display collected information through a Flutter application.
- Establish a foundation for future predictive maintenance and fault detection.

## 3. System Architecture

DS18B20 Temperature Sensor  
↓  
ESP32 Microcontroller  
↑  
ADXL345 Vibration Sensor  
↓  
Wi-Fi Communication  
↓  
Firebase Realtime Database  
↓  
Flutter Mobile Application

## 4. Hardware Components

| Component | Purpose |
|---|---|
| ESP32 DevKit V1 | Main microcontroller |
| DS18B20 | Temperature measurement |
| ADXL345 | Three-axis vibration measurement |
| Connecting wires | Hardware interfacing |

## 5. Software and Technologies

- Arduino IDE
- Embedded C/C++
- ESP32
- OneWire and DallasTemperature libraries
- Adafruit ADXL345 library
- I²C communication
- Firebase Realtime Database
- Flutter
- Dart

## 6. Working Principle

1. The DS18B20 sensor measures temperature.
2. The ADXL345 accelerometer collects vibration samples along the X, Y and Z axes.
3. The ESP32 processes the samples and calculates vibration RMS and peak-to-peak values.
4. The ESP32 connects to Wi-Fi and sends the sensor readings to Firebase.
5. The Flutter application retrieves the data from Firebase for monitoring.

## 7. Data Processing

The firmware calculates:

- Mean acceleration for each axis.
- Vibration RMS for X, Y and Z axes.
- Total vibration RMS.
- Vibration peak-to-peak value.

The mean acceleration is subtracted from each sample to remove the DC component before calculating vibration RMS.

## 8. Repository Structure

```text
Industrial-Motor-Predictive-Maintenance/
│
├── firmware/
│   └── ESP32_code.ino
│
├── flutter-app/
│   ├── android/
│   ├── lib/
│   ├── test/
│   ├── pubspec.yaml
│   └── pubspec.lock
│
├── firebase/
│   └── README.md
│
├── docs/
│
├── images/
│
└── README.md
```

## 9. Current Implementation

- ESP32 sensor interfacing.
- Temperature acquisition using DS18B20.
- Vibration acquisition using ADXL345.
- Vibration parameter calculation.
- Firebase Realtime Database integration.
- Flutter mobile application integration.

## 10. Future Enhancements

- Develop machine learning-based motor fault detection.
- Introduce abnormal condition detection and alerts.
- Improve vibration analysis and trend monitoring.
- Add more sensor parameters for comprehensive motor health monitoring.
- Validate the system using real industrial motor operating conditions.

## 11. Team Project

Academic Senior Design Project (SDP)  
Department of Electronics and Communication Engineering  
KLE Technological University

---

**Note:** This is an academic prototype. Advanced fault prediction and real-world industrial validation are future enhancements.
