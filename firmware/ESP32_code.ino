
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <OneWire.h>
#include <DallasTemperature.h>
#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_ADXL345_U.h>
#include <math.h>

// ========================================
// WIFI CONFIGURATION
// ========================================

// Enter your credentials locally.
// Never commit actual Wi-Fi credentials to GitHub.

const char* ssid = "YOUR_WIFI_SSID";
const char* password = "YOUR_WIFI_PASSWORD";

// ========================================
// FIREBASE CONFIGURATION
// ========================================

const char* firebaseURL =
"https://motorpredictivemaintenan-3226f-default-rtdb.asia-southeast1.firebasedatabase.app/sensorData.json";

// ========================================
// SENSOR CONFIGURATION
// ========================================

// DS18B20 temperature sensor
#define ONE_WIRE_BUS 4

OneWire oneWire(ONE_WIRE_BUS);
DallasTemperature tempSensor(&oneWire);

// ADXL345 accelerometer
Adafruit_ADXL345_Unified accel =
    Adafruit_ADXL345_Unified(12345);

// I2C pins
#define SDA_PIN 21
#define SCL_PIN 22

// ========================================
// VIBRATION SAMPLING
// ========================================

const int SAMPLE_COUNT = 200;
const int SAMPLE_DELAY_MS = 5;

unsigned long readingNumber = 0;

// ========================================
// WIFI CONNECTION FUNCTION
// ========================================

bool connectWiFi() {

  Serial.println("Connecting to WiFi...");

  WiFi.begin(ssid, password);

  unsigned long startTime = millis();

  while (WiFi.status() != WL_CONNECTED &&
         millis() - startTime < 20000) {

    delay(500);
    Serial.print(".");
  }

  if (WiFi.status() == WL_CONNECTED) {

    Serial.println("\nWiFi Connected!");
    Serial.print("IP Address: ");
    Serial.println(WiFi.localIP());

    return true;
  }

  Serial.println("\nWiFi connection failed!");
  return false;
}

// ========================================
// SETUP
// ========================================

void setup() {

  Serial.begin(115200);
  delay(1000);

  Serial.println("\nIndustrial Motor Predictive Maintenance");
  Serial.println("Initializing sensors...");

  // Initialize DS18B20
  tempSensor.begin();

  // Initialize I2C
  Wire.begin(SDA_PIN, SCL_PIN);

  // Initialize ADXL345
  if (!accel.begin()) {

    Serial.println("ADXL345 not detected!");

    while (1) {
      delay(1000);
    }
  }

  accel.setRange(ADXL345_RANGE_16_G);
  accel.setDataRate(ADXL345_DATARATE_200_HZ);

  Serial.println("Temperature sensor initialized!");
  Serial.println("ADXL345 initialized!");

  // Connect to WiFi
  connectWiFi();

  Serial.println("System initialization complete!");
}

// ========================================
// MAIN LOOP
// ========================================

void loop() {

  // ======================================
  // 1. CHECK WIFI CONNECTION
  // ======================================

  if (WiFi.status() != WL_CONNECTED) {

    Serial.println("WiFi disconnected!");
    
    if (!connectWiFi()) {
      delay(5000);
      return;
    }
  }

  // ======================================
  // 2. READ TEMPERATURE
  // ======================================

  tempSensor.requestTemperatures();

  float temperature = tempSensor.getTempCByIndex(0);

  if (temperature == DEVICE_DISCONNECTED_C) {

    Serial.println("Temperature sensor error!");
    delay(2000);
    return;
  }

  // ======================================
  // 3. COLLECT VIBRATION SAMPLES
  // ======================================

  float xSamples[SAMPLE_COUNT];
  float ySamples[SAMPLE_COUNT];
  float zSamples[SAMPLE_COUNT];

  float sumX = 0;
  float sumY = 0;
  float sumZ = 0;

  for (int i = 0; i < SAMPLE_COUNT; i++) {

    sensors_event_t event;

    accel.getEvent(&event);

    xSamples[i] = event.acceleration.x;
    ySamples[i] = event.acceleration.y;
    zSamples[i] = event.acceleration.z;

    sumX += xSamples[i];
    sumY += ySamples[i];
    sumZ += zSamples[i];

    delay(SAMPLE_DELAY_MS);
  }

  // ======================================
  // 4. CALCULATE MEAN ACCELERATION
  // ======================================

  float meanX = sumX / SAMPLE_COUNT;
  float meanY = sumY / SAMPLE_COUNT;
  float meanZ = sumZ / SAMPLE_COUNT;

  float sumSqX = 0;
  float sumSqY = 0;
  float sumSqZ = 0;

  float minMag = 10000;
  float maxMag = 0;

  // ======================================
  // 5. REMOVE GRAVITY / DC COMPONENT
  // ======================================

  for (int i = 0; i < SAMPLE_COUNT; i++) {

    float vibrationX = xSamples[i] - meanX;
    float vibrationY = ySamples[i] - meanY;
    float vibrationZ = zSamples[i] - meanZ;

    sumSqX += vibrationX * vibrationX;
    sumSqY += vibrationY * vibrationY;
    sumSqZ += vibrationZ * vibrationZ;

    float magnitude = sqrt(
      vibrationX * vibrationX +
      vibrationY * vibrationY +
      vibrationZ * vibrationZ
    );

    if (magnitude < minMag) {
      minMag = magnitude;
    }

    if (magnitude > maxMag) {
      maxMag = magnitude;
    }
  }

  // ======================================
  // 6. CALCULATE VIBRATION RMS
  // ======================================

  float rmsX = sqrt(sumSqX / SAMPLE_COUNT);
  float rmsY = sqrt(sumSqY / SAMPLE_COUNT);
  float rmsZ = sqrt(sumSqZ / SAMPLE_COUNT);

  float totalRMS = sqrt(
    (sumSqX + sumSqY + sumSqZ) / SAMPLE_COUNT
  );

  float vibrationPeakToPeak = maxMag - minMag;

  // ======================================
  // 7. DISPLAY SENSOR DATA
  // ======================================

  Serial.println("\n========== MOTOR SENSOR DATA ==========");

  Serial.print("Temperature: ");
  Serial.print(temperature, 2);
  Serial.println(" °C");

  Serial.print("RMS X: ");
  Serial.print(rmsX, 4);
  Serial.println(" m/s^2");

  Serial.print("RMS Y: ");
  Serial.print(rmsY, 4);
  Serial.println(" m/s^2");

  Serial.print("RMS Z: ");
  Serial.print(rmsZ, 4);
  Serial.println(" m/s^2");

  Serial.print("Total Vibration RMS: ");
  Serial.print(totalRMS, 4);
  Serial.println(" m/s^2");

  Serial.print("Vibration Peak-to-Peak: ");
  Serial.print(vibrationPeakToPeak, 4);
  Serial.println(" m/s^2");

  // ======================================
  // 8. UPLOAD DATA TO FIREBASE
  // ======================================

  WiFiClientSecure client;

  // TEMPORARY TESTING ONLY:
  // This disables TLS certificate verification.
  // Use proper server certificate validation
  // before deploying this system.

  client.setInsecure();

  HTTPClient https;

  if (https.begin(client, firebaseURL)) {

    https.addHeader("Content-Type", "application/json");

    readingNumber++;

    String jsonData = "{";

    jsonData += "\"reading\":" + String(readingNumber) + ",";
    jsonData += "\"temperature\":" + String(temperature, 2) + ",";
    jsonData += "\"rmsX\":" + String(rmsX, 4) + ",";
    jsonData += "\"rmsY\":" + String(rmsY, 4) + ",";
    jsonData += "\"rmsZ\":" + String(rmsZ, 4) + ",";
    jsonData += "\"totalRMS\":" + String(totalRMS, 4) + ",";
    jsonData += "\"vibrationPeakToPeak\":" +
                String(vibrationPeakToPeak, 4) + ",";
    jsonData += "\"time_ms\":" + String(millis()) + ",";
    jsonData += "\"server_time\":{\".sv\":\"timestamp\"}";

    jsonData += "}";

    int httpResponseCode = https.POST(jsonData);

    Serial.print("\nFirebase response: ");
    Serial.println(httpResponseCode);

    if (httpResponseCode > 0) {
      Serial.println(https.getString());
    } else {
      Serial.println("Firebase upload failed!");
    }

    https.end();

  } else {

    Serial.println("Unable to connect to Firebase!");
  }

  Serial.println("======================================");

  // Wait before next reading
  delay(5000);
}
