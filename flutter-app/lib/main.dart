import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:fl_chart/fl_chart.dart';

import 'firebase_options.dart';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Initialize local notifications
  const AndroidInitializationSettings androidSettings =
      AndroidInitializationSettings('@mipmap/ic_launcher');

  const InitializationSettings initializationSettings = InitializationSettings(
    android: androidSettings,
  );

  final FlutterLocalNotificationsPlugin localNotifications =
      FlutterLocalNotificationsPlugin();

  await localNotifications.initialize(settings: initializationSettings);

  // Create Android notification channel
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'motor_alerts',
    'Motor Alerts',
    description: 'Alerts for motor temperature and sensor status',
    importance: Importance.max,
  );

  await localNotifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(channel);

  // Initialize Firebase Cloud Messaging
  FirebaseMessaging messaging = FirebaseMessaging.instance;

  // Request notification permission
  NotificationSettings settings = await messaging.requestPermission(
    alert: true,
    badge: true,
    sound: true,
  );

  print('Notification permission: ${settings.authorizationStatus}');

  // Register device for Firebase Cloud Messaging
  await messaging.register();

  messaging.onRegistered.listen((event) {
    debugPrint('FCM registration: $event');
  });

  // Display push notifications while the app is open
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    final notification = message.notification;

    if (notification != null) {
      localNotifications.show(
        id: notification.hashCode,
        title: notification.title ?? 'Motor Alert',
        body: notification.body ?? 'A motor monitoring alert was received.',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'motor_alerts',
            'Motor Alerts',
            channelDescription:
                'Alerts for motor temperature and sensor status',
            importance: Importance.max,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
      );
    }
  });

  // Handle notification taps when app is in background
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    debugPrint('Notification tapped: ${message.data}');
  });

  // Handle notification tap when app was completely closed
  final initialMessage = await FirebaseMessaging.instance.getInitialMessage();

  if (initialMessage != null) {
    debugPrint('App opened from notification: ${initialMessage.data}');
  }

  runApp(const MotorMonitoringApp());
}

class MotorMonitoringApp extends StatelessWidget {
  const MotorMonitoringApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Motor Monitoring',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1769AA)),
        useMaterial3: true,
      ),
      home: const DashboardPage(),
    );
  }
}

// EXISTING CLASS STARTS HERE

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  // Adjustable demonstration warning thresholds.
  // These are not certified motor safety or fault limits.
  double temperatureWarningLimit = 35.0;
  double vibrationWarningLimit = 0.5;

  // Adjustable demonstration critical thresholds.
  // Keep each critical threshold above its warning threshold.
  double temperatureCriticalLimit = 70.0;
  double vibrationCriticalLimit = 2.0;

  // FastAPI connection and CWRU dataset demo state.
  final TextEditingController _apiBaseUrlController = TextEditingController();

  // Manually entered vibration features sent to the trained Random Forest model.
  final TextEditingController _rmsController = TextEditingController();
  final TextEditingController _stdController = TextEditingController();
  final TextEditingController _peakToPeakController = TextEditingController();
  final TextEditingController _kurtosisController = TextEditingController();
  final TextEditingController _skewnessController = TextEditingController();
  final TextEditingController _crestFactorController = TextEditingController();

  bool _isMlLoading = false;
  String? _mlError;
  Map<String, dynamic>? _mlResult;
  final List<Map<String, dynamic>> _mlHistory = [];

  @override
  void dispose() {
    _apiBaseUrlController.dispose();
    _rmsController.dispose();
    _stdController.dispose();
    _peakToPeakController.dispose();
    _kurtosisController.dispose();
    _skewnessController.dispose();
    _crestFactorController.dispose();
    super.dispose();
  }

  Future<void> _runMlDemo() async {
    final baseUrl = _apiBaseUrlController.text.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );

    if (baseUrl.isEmpty) {
      setState(() {
        _mlError = 'Enter your laptop FastAPI address, including :8000.';
      });
      return;
    }

    final parsedBaseUrl = Uri.tryParse(baseUrl);

    if (parsedBaseUrl == null ||
        !parsedBaseUrl.hasScheme ||
        parsedBaseUrl.host.isEmpty) {
      setState(() {
        _mlError = 'Enter a valid address, e.g. http://192.168.1.5:8000';
      });
      return;
    }

    // Read and validate all six manually entered numeric features.
    final inputControllers = <String, TextEditingController>{
      'RMS': _rmsController,
      'Standard_Deviation': _stdController,
      'Peak_to_Peak': _peakToPeakController,
      'Kurtosis': _kurtosisController,
      'Skewness': _skewnessController,
      'Crest_Factor': _crestFactorController,
    };

    final Map<String, dynamic> features = {};

    for (final entry in inputControllers.entries) {
      final value = double.tryParse(entry.value.text.trim());

      if (value == null || !value.isFinite) {
        setState(() {
          _mlError =
              'Enter a valid numeric value for ${entry.key.replaceAll('_', ' ')}.';
        });
        return;
      }

      features[entry.key] = value;
    }

    setState(() {
      _isMlLoading = true;
      _mlError = null;
      _mlResult = null;
    });

    try {
      // Send the manually entered features directly to the Random Forest API.
      // No dataset sample or condition is selected by the app.
      final predictUri = Uri.parse('$baseUrl/predict');

      final predictResponse = await http
          .post(
            predictUri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(features),
          )
          .timeout(const Duration(seconds: 20));

      if (predictResponse.statusCode != 200) {
        throw Exception(
          'Prediction request failed (${predictResponse.statusCode}): '
          '${predictResponse.body}',
        );
      }

      final prediction =
          jsonDecode(predictResponse.body) as Map<String, dynamic>;

      final result = <String, dynamic>{
        'predicted_condition': prediction['predicted_condition'] ?? 'Unknown',
        'confidence': prediction['confidence'] ?? 0,
        'model': prediction['model'] ?? 'Random Forest',
        'data_source': prediction['data_source'] ?? 'CWRU research dataset',
        'input_type': 'Manually entered features',
      };

      if (!mounted) return;

      setState(() {
        _mlResult = result;
        _mlHistory.insert(0, result);

        if (_mlHistory.length > 5) {
          _mlHistory.removeLast();
        }
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _mlError = 'Could not run prediction: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isMlLoading = false;
        });
      }
    }
  }

  Widget _buildMlFeatureField({
    required String label,
    required TextEditingController controller,
    required String hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        enabled: !_isMlLoading,
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _buildMlPredictionCard() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'MOTOR FAULT PREDICTION',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Enter vibration features manually. The Random Forest model will predict the motor condition from these values.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _apiBaseUrlController,
              enabled: !_isMlLoading,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'FastAPI server address',
                hintText: 'http://192.168.1.5:8000',
                prefixIcon: Icon(Icons.link),
                border: OutlineInputBorder(),
                helperText: 'Enter your laptop IP address and port 8000.',
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'VIBRATION FEATURES',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            _buildMlFeatureField(
              label: 'RMS',
              controller: _rmsController,
              hint: 'e.g. 0.25',
            ),
            _buildMlFeatureField(
              label: 'Standard Deviation',
              controller: _stdController,
              hint: 'e.g. 0.18',
            ),
            _buildMlFeatureField(
              label: 'Peak to Peak',
              controller: _peakToPeakController,
              hint: 'e.g. 0.75',
            ),
            _buildMlFeatureField(
              label: 'Kurtosis',
              controller: _kurtosisController,
              hint: 'e.g. 3.2',
            ),
            _buildMlFeatureField(
              label: 'Skewness',
              controller: _skewnessController,
              hint: 'e.g. 0.1',
            ),
            _buildMlFeatureField(
              label: 'Crest Factor',
              controller: _crestFactorController,
              hint: 'e.g. 2.5',
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isMlLoading ? null : _runMlDemo,
                icon: const Icon(Icons.analytics),
                label: const Text('Predict Motor Condition'),
              ),
            ),
            if (_isMlLoading) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              const Text(
                'Sending entered features to the Random Forest model...',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
            if (_mlError != null) ...[
              const SizedBox(height: 12),
              Text(
                _mlError!,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ],
            if (_mlResult != null) ...[
              const SizedBox(height: 14),
              const Divider(),
              const Text(
                'PREDICTION RESULT',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              _mlResultRow(
                'Predicted motor condition',
                '${_mlResult!['predicted_condition']}',
              ),
              _mlResultRow('Model confidence', '${_mlResult!['confidence']}%'),
              _mlResultRow('Model', '${_mlResult!['model']}'),
              _mlResultRow('Training data', '${_mlResult!['data_source']}'),
              const SizedBox(height: 8),
              const Text(
                'This is an experimental prediction, not a confirmed diagnosis. '
                'The model was trained using CWRU research data. Entered values '
                'should use the same feature definitions, units and scale as '
                'the training data. ESP32 bench readings are not automatically '
                'validated model inputs.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
            if (_mlHistory.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Divider(),
              const Text(
                'RECENT ML PREDICTIONS',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              ..._mlHistory.map(
                (item) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history, color: Colors.blueGrey),
                  title: Text('${item['predicted_condition']}'),
                  subtitle: Text(
                    'Manual input • Confidence: ${item['confidence']}%',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _mlResultRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: const TextStyle(color: Colors.black54)),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sensorRef = FirebaseDatabase.instance.ref('sensorData');

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FA),
      appBar: AppBar(
        title: const Text(
          'MOTOR MONITORING',
          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
        ),
        backgroundColor: const Color(0xFF1769AA),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DatabaseEvent>(
        stream: sensorRef.orderByChild('server_time').limitToLast(20).onValue,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Firebase Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final rawData = snapshot.data!.snapshot.value;

          if (rawData == null) {
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'SYSTEM OVERVIEW',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.black54,
                  ),
                ),
                const SizedBox(height: 15),
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.cloud_off,
                      color: Colors.red,
                      size: 32,
                    ),
                    title: const Text('ESP32 Offline'),
                    subtitle: const Text(
                      'No sensor readings received from Firebase.',
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.thermostat, color: Colors.red),
                    title: const Text('Temperature Sensor'),
                    subtitle: const Text('Not Connected — No Data'),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.vibration, color: Colors.red),
                    title: const Text('Vibration Sensor'),
                    subtitle: const Text('Not Connected — No Data'),
                  ),
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        const Text(
                          'TEMPERATURE GRAPH',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 30),
                        const Icon(
                          Icons.show_chart,
                          size: 45,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 10),
                        const Text('No temperature data available'),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        const Text(
                          'VIBRATION GRAPH',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 30),
                        const Icon(
                          Icons.show_chart,
                          size: 45,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 10),
                        const Text('No vibration data available'),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.health_and_safety, color: Colors.blue),
                    title: Text('Condition Assessment'),
                    subtitle: Text('Waiting for valid sensor data.'),
                  ),
                ),
                const SizedBox(height: 18),
                _buildMlPredictionCard(),
              ],
            );
          }

          final Map<dynamic, dynamic> records =
              rawData as Map<dynamic, dynamic>;

          final List<Map<String, dynamic>> readings = [];

          records.forEach((key, value) {
            if (value is Map) {
              final temperature = value['temperature'];
              final time = value['time_ms'];

              if (temperature is num && time is num) {
                readings.add({
                  'temperature': temperature.toDouble(),
                  'time_ms': time.toInt(),
                  'reading': value['reading'] ?? 0,
                  'server_time': value['server_time'],

                  // ADXL345 vibration readings
                  'rmsX': (value['rmsX'] as num?)?.toDouble() ?? 0.0,
                  'rmsY': (value['rmsY'] as num?)?.toDouble() ?? 0.0,
                  'rmsZ': (value['rmsZ'] as num?)?.toDouble() ?? 0.0,
                  'totalRMS': (value['totalRMS'] as num?)?.toDouble() ?? 0.0,
                  'vibrationPeakToPeak':
                      (value['vibrationPeakToPeak'] as num?)?.toDouble() ?? 0.0,
                });
              }
            }
          });

          readings.sort((a, b) => a['server_time'].compareTo(b['server_time']));

          if (readings.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No valid sensor readings available.\n'
                  'ESP32 and sensors may be offline or disconnected.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Colors.red),
                ),
              ),
            );
          }

          final latest = readings.last;
          final serverTime = latest['server_time'];

          final bool isOnline =
              serverTime is num &&
              DateTime.now().millisecondsSinceEpoch - serverTime.toInt() <
                  15000;

          final currentTemperature = (latest['temperature'] as num).toDouble();

          final currentVibration = (latest['totalRMS'] as num).toDouble();

          // Rule-based demonstration only; this is not a diagnosis
          // of an actual connected industrial motor.
          final bool isCritical =
              currentTemperature >= temperatureCriticalLimit ||
              currentVibration >= vibrationCriticalLimit;

          final bool isWarning =
              currentTemperature >= temperatureWarningLimit ||
              currentVibration >= vibrationWarningLimit;

          final String conditionStatus = !isOnline
              ? 'DATA STALE'
              : isCritical
              ? 'ABNORMAL'
              : isWarning
              ? 'WARNING'
              : 'NORMAL';

          final Color conditionColor = !isOnline
              ? Colors.grey
              : isCritical
              ? Colors.red
              : isWarning
              ? Colors.orange
              : Colors.green;

          final IconData conditionIcon = !isOnline
              ? Icons.cloud_off
              : isCritical
              ? Icons.error
              : isWarning
              ? Icons.warning_amber_rounded
              : Icons.check_circle;

          final temperatures = readings
              .map((e) => e['temperature'] as double)
              .toList();

          final minTemp = temperatures.reduce((a, b) => a < b ? a : b);

          final maxTemp = temperatures.reduce((a, b) => a > b ? a : b);

          final chartSpots = <FlSpot>[];

          for (int i = 0; i < readings.length; i++) {
            chartSpots.add(
              FlSpot(i.toDouble(), readings[i]['temperature'] as double),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // MOTOR CONDITION ASSESSMENT
              Card(
                color: conditionColor.withValues(alpha: 0.08),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MOTOR CONDITION ASSESSMENT',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          conditionIcon,
                          color: conditionColor,
                          size: 36,
                        ),
                        title: Text(
                          conditionStatus,
                          style: TextStyle(
                            color: conditionColor,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          !isOnline
                              ? 'Latest sensor data is older than 15 seconds. '
                                    'Condition cannot be assessed as live.'
                              : isCritical
                              ? 'One or more readings crossed a critical threshold.'
                              : isWarning
                              ? 'One or more readings crossed a warning threshold.'
                              : 'Current readings are within the configured thresholds.',
                        ),
                      ),
                      const Divider(),
                      Text(
                        'Temperature: '
                        '${currentTemperature.toStringAsFixed(2)} °C',
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Total vibration RMS: '
                        '${currentVibration.toStringAsFixed(4)} m/s²',
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Warning thresholds: '
                        '${temperatureWarningLimit.toStringAsFixed(1)} °C / '
                        '${vibrationWarningLimit.toStringAsFixed(2)} m/s²',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Critical thresholds: '
                        '${temperatureCriticalLimit.toStringAsFixed(1)} °C / '
                        '${vibrationCriticalLimit.toStringAsFixed(2)} m/s²',
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Demo thresholds only. These values are not validated '
                        'motor fault limits. The DS18B20 measures probe/surface '
                        'temperature, not winding temperature. No actual motor '
                        'is connected.',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 15),

              const Text(
                'SYSTEM OVERVIEW',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black54,
                ),
              ),

              const SizedBox(height: 15),

              Row(
                children: [
                  Expanded(
                    child: _infoCard(
                      'LATEST TEMPERATURE',
                      '${latest['temperature'].toStringAsFixed(2)} °C',
                      Icons.thermostat,
                      Colors.deepOrange,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _infoCard(
                      'TOTAL VIBRATION RMS',
                      '${latest['totalRMS'].toStringAsFixed(4)} m/s²',
                      Icons.vibration,
                      Colors.deepPurple,
                    ),
                  ),
                ],
              ),

              Card(
                child: ListTile(
                  leading: const Icon(Icons.access_time, color: Colors.blue),
                  title: const Text('Last Sensor Update'),
                  subtitle: Text(
                    latest['server_time'] is num
                        ? DateTime.fromMillisecondsSinceEpoch(
                            (latest['server_time'] as num).toInt(),
                          ).toLocal().toString().split('.').first
                        : 'Timestamp unavailable',
                  ),
                ),
              ),

              const SizedBox(height: 15),

              const Text(
                'LIVE TEMPERATURE MONITORING',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black54,
                ),
              ),

              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: _infoCard(
                      'MINIMUM',
                      '${minTemp.toStringAsFixed(2)} °C',
                      Icons.south,
                      Colors.green,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _infoCard(
                      'MAXIMUM',
                      '${maxTemp.toStringAsFixed(2)} °C',
                      Icons.north,
                      Colors.red,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              _infoCard(
                'LATEST TEMPERATURE',
                '${latest['temperature'].toStringAsFixed(2)} °C',
                Icons.thermostat,
                Colors.deepOrange,
              ),

              const SizedBox(height: 15),

              Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LIVE TEMPERATURE GRAPH',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Latest 20 Firebase readings',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                      const SizedBox(height: 25),
                      SizedBox(
                        height: 230,
                        child: LineChart(
                          LineChartData(
                            minX: 0,
                            maxX: (chartSpots.length - 1).toDouble(),
                            minY: minTemp - 2,
                            maxY: maxTemp + 2,
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                            ),
                            borderData: FlBorderData(show: true),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              bottomTitles: const AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 28,
                                ),
                              ),
                              leftTitles: AxisTitles(
                                axisNameWidget: const Text('°C'),
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 45,
                                  interval: 1,
                                ),
                              ),
                            ),
                            lineBarsData: [
                              LineChartBarData(
                                spots: chartSpots,
                                isCurved: true,
                                color: Colors.deepOrange,
                                barWidth: 3,
                                dotData: const FlDotData(show: true),
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: Colors.deepOrange.withValues(
                                    alpha: 0.12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                'LIVE VIBRATION MONITORING',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black54,
                ),
              ),

              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: _infoCard(
                      'X-AXIS RMS',
                      '${latest['rmsX'].toStringAsFixed(4)} m/s²',
                      Icons.show_chart,
                      Colors.blue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _infoCard(
                      'Y-AXIS RMS',
                      '${latest['rmsY'].toStringAsFixed(4)} m/s²',
                      Icons.show_chart,
                      Colors.green,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: _infoCard(
                      'Z-AXIS RMS',
                      '${latest['rmsZ'].toStringAsFixed(4)} m/s²',
                      Icons.show_chart,
                      Colors.orange,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _infoCard(
                      'TOTAL VIBRATION RMS',
                      '${latest['totalRMS'].toStringAsFixed(4)} m/s²',
                      Icons.vibration,
                      Colors.deepPurple,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              _infoCard(
                'VIBRATION PEAK-TO-PEAK',
                '${latest['vibrationPeakToPeak'].toStringAsFixed(4)} m/s²',
                Icons.multiline_chart,
                Colors.red,
              ),

              const SizedBox(height: 25),
              const SizedBox(height: 20),

              // LIVE VIBRATION GRAPH
              Builder(
                builder: (context) {
                  final vibrationSpots = readings.asMap().entries.map((entry) {
                    return FlSpot(
                      entry.key.toDouble(),
                      entry.value['totalRMS'] as double,
                    );
                  }).toList();

                  final vibrationMaxY = readings
                      .map((e) => e['totalRMS'] as double)
                      .reduce((a, b) => a > b ? a : b);

                  return Card(
                    elevation: 2,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'LIVE VIBRATION GRAPH',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Total RMS - Latest 20 Firebase readings',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                          const SizedBox(height: 25),
                          SizedBox(
                            height: 230,
                            child: LineChart(
                              LineChartData(
                                minX: 0,
                                maxX: (vibrationSpots.length - 1).toDouble(),
                                minY: 0,
                                maxY: vibrationMaxY > 0
                                    ? vibrationMaxY * 1.2
                                    : 1,
                                gridData: const FlGridData(show: true),
                                borderData: FlBorderData(show: true),
                                titlesData: const FlTitlesData(
                                  topTitles: AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  rightTitles: AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(showTitles: true),
                                  ),
                                  leftTitles: AxisTitles(
                                    axisNameWidget: Text('m/s²'),
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      reservedSize: 50,
                                    ),
                                  ),
                                ),
                                lineBarsData: [
                                  LineChartBarData(
                                    spots: vibrationSpots,
                                    isCurved: true,
                                    color: Colors.deepPurple,
                                    barWidth: 3,
                                    dotData: const FlDotData(show: true),
                                    belowBarData: BarAreaData(
                                      show: true,
                                      color: Colors.deepPurple.withValues(
                                        alpha: 0.12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              // TEMPERATURE ALERT
              Builder(
                builder: (context) {
                  final currentTemp = (latest['temperature'] as num).toDouble();

                  final isTemperatureHigh =
                      currentTemp >= temperatureWarningLimit;

                  return Card(
                    color: isTemperatureHigh
                        ? Colors.red.shade50
                        : Colors.green.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              isTemperatureHigh
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle,
                              color: isTemperatureHigh
                                  ? Colors.red
                                  : Colors.green,
                              size: 32,
                            ),
                            title: Text(
                              isTemperatureHigh
                                  ? 'Temperature Warning'
                                  : 'Temperature Normal',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              'Current: ${currentTemp.toStringAsFixed(2)} °C',
                            ),
                          ),
                          const Divider(),
                          Text(
                            'Set Warning Limit: '
                            '${temperatureWarningLimit.toStringAsFixed(1)} °C',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Slider(
                            value: temperatureWarningLimit,
                            min: 25,
                            max: 69,
                            divisions: 44,
                            label:
                                '${temperatureWarningLimit.toStringAsFixed(1)} °C',
                            onChanged: (value) {
                              setState(() {
                                temperatureWarningLimit = value;
                              });
                            },
                          ),
                          const Text(
                            'Adjust this demonstration warning threshold. '
                            'It is not a certified motor safety limit.',
                            style: TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Set Critical Limit: '
                            '${temperatureCriticalLimit.toStringAsFixed(1)} °C',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Slider(
                            value: temperatureCriticalLimit,
                            min: (temperatureWarningLimit + 1)
                                .clamp(26.0, 99.0)
                                .toDouble(),
                            max: 100,
                            divisions:
                                (100 -
                                        (temperatureWarningLimit + 1).clamp(
                                          26.0,
                                          99.0,
                                        ))
                                    .round()
                                    .clamp(1, 100)
                                    .toInt(),
                            label:
                                '${temperatureCriticalLimit.toStringAsFixed(1)} °C',
                            onChanged: (value) {
                              setState(() {
                                temperatureCriticalLimit = value;
                              });
                            },
                          ),
                          const Text(
                            'Critical limit must remain above the warning limit.',
                            style: TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 12),

              // VIBRATION WARNING ALERT
              Builder(
                builder: (context) {
                  final currentVibration = (latest['totalRMS'] as num)
                      .toDouble();

                  final isVibrationHigh =
                      currentVibration >= vibrationWarningLimit;

                  return Card(
                    color: isVibrationHigh
                        ? Colors.orange.shade50
                        : Colors.green.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              isVibrationHigh
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle,
                              color: isVibrationHigh
                                  ? Colors.orange
                                  : Colors.green,
                              size: 32,
                            ),
                            title: Text(
                              isVibrationHigh
                                  ? 'High Vibration Warning'
                                  : 'Vibration Normal',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              'Current: '
                              '${currentVibration.toStringAsFixed(4)} m/s²',
                            ),
                          ),
                          const Divider(),
                          Text(
                            'Set Warning Limit: '
                            '${vibrationWarningLimit.toStringAsFixed(2)} m/s²',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Slider(
                            value: vibrationWarningLimit,
                            min: 0.1,
                            max: 1.9,
                            divisions: 18,
                            label:
                                '${vibrationWarningLimit.toStringAsFixed(2)} m/s²',
                            onChanged: (value) {
                              setState(() {
                                vibrationWarningLimit = value;
                              });
                            },
                          ),
                          const Text(
                            'Demonstration warning threshold only. '
                            'Not a certified motor fault limit.',
                            style: TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Set Critical Limit: '
                            '${vibrationCriticalLimit.toStringAsFixed(2)} m/s²',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Slider(
                            value: vibrationCriticalLimit,
                            min: (vibrationWarningLimit + 0.1)
                                .clamp(0.2, 4.9)
                                .toDouble(),
                            max: 5.0,
                            divisions:
                                (5.0 -
                                        (vibrationWarningLimit + 0.1).clamp(
                                          0.2,
                                          4.9,
                                        ) >
                                    0
                                ? ((5.0 -
                                              (vibrationWarningLimit + 0.1)
                                                  .clamp(0.2, 4.9)) *
                                          10)
                                      .round()
                                      .clamp(1, 50)
                                      .toInt()
                                : 1),
                            label:
                                '${vibrationCriticalLimit.toStringAsFixed(2)} m/s²',
                            onChanged: (value) {
                              setState(() {
                                vibrationCriticalLimit = value;
                              });
                            },
                          ),
                          const Text(
                            'Critical limit must remain above the warning limit.',
                            style: TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 20),

              // STATUS
              const Text(
                'STATUS',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 12),

              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        isOnline ? Icons.wifi : Icons.wifi_off,
                        color: isOnline ? Colors.green : Colors.red,
                      ),
                      title: const Text('ESP32 Status'),
                      subtitle: Text(
                        isOnline
                            ? 'CONNECTED - Receiving live data'
                            : 'DISCONNECTED - No recent data',
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.thermostat,
                        color: Colors.deepOrange,
                      ),
                      title: const Text('Temperature Monitoring'),
                      subtitle: Text(
                        'Last recorded DS18B20 reading: '
                        '${latest['temperature'].toStringAsFixed(2)} °C',
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        isOnline ? Icons.vibration : Icons.cloud_off,
                        color: isOnline ? Colors.green : Colors.red,
                      ),
                      title: const Text('Vibration Monitoring'),
                      subtitle: Text(
                        isOnline
                            ? 'Receiving sensor data\n'
                                  'Total RMS: '
                                  '${latest['totalRMS'].toStringAsFixed(4)} m/s²'
                            : 'No recent sensor data available',
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(conditionIcon, color: conditionColor),
                      title: const Text('Rule-Based Condition'),
                      subtitle: Text('Current status: $conditionStatus'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // MOTOR FAULT PREDICTION - MOVED BELOW STATUS
              _buildMlPredictionCard(),

              const SizedBox(height: 20),

              const Text(
                'RECENT READINGS',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 10),

              ...readings.reversed.map((item) {
                final readingTime = item['server_time'] is num
                    ? DateTime.fromMillisecondsSinceEpoch(
                        (item['server_time'] as num).toInt(),
                      ).toLocal().toString().split('.').first
                    : 'Time unavailable';

                return Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.sensors,
                      color: Colors.deepPurple,
                    ),
                    title: Text(
                      'Temperature: '
                      '${(item['temperature'] as num).toDouble().toStringAsFixed(2)} °C',
                    ),
                    subtitle: Text(
                      'Total vibration RMS: '
                      '${(item['totalRMS'] as num).toDouble().toStringAsFixed(4)} m/s²'
                      '\nReading: ${item['reading']}  •  $readingTime',
                    ),
                    isThreeLine: true,
                  ),
                );
              }),

              const SizedBox(height: 15),

              const Text(
                'Note: This is a rule-based demonstration using adjustable thresholds. '
                'It does not diagnose an actual motor. DS18B20 measures '
                'probe/surface temperature, not winding temperature.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _infoCard(String title, String value, IconData icon, Color color) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 5),
            Text(
              title,
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
