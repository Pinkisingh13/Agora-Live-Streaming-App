import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:frontend/live_stream_screen.dart';
import 'package:permission_handler/permission_handler.dart';




Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: ".env");
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Live Stream App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

//! Home Screen
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController channelController = TextEditingController();
  final TextEditingController codeController = TextEditingController();

  @override
  void dispose() {
    channelController.dispose();
    codeController.dispose();
    super.dispose();
  }

  //! checking camera and mic with better handling for denied permissions
  Future<bool> requestPermissions() async {

    // Check current status first
    var cameraStatus = await Permission.camera.status;
    var micStatus = await Permission.microphone.status;

    // If already granted, return true
    if (cameraStatus.isGranted && micStatus.isGranted) {
      return true;
    }

    // Request permissions
    var status1 = await Permission.camera.request();
    var status2 = await Permission.microphone.request();

    if (status1.isGranted && status2.isGranted) {
      return true;
    }

    // Check if permanently denied
    if (status1.isPermanentlyDenied || status2.isPermanentlyDenied) {
    
      if (mounted) {
        await _showPermissionSettingsDialog();
      }
      return false;
    }

    // If denied (not permanently)
    if (status1.isDenied || status2.isDenied) {
      if (mounted) {
        return await _showPermissionDeniedDialog();
      }
    }

    return false;
  }

  //! Dialog shown when permissions are permanently denied
  Future<void> _showPermissionSettingsDialog() async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange),
              SizedBox(width: 10),
              Text('Permissions Required'),
            ],
          ),
          content: const SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Camera and microphone permissions are required for live streaming.',
                  style: TextStyle(fontSize: 16),
                ),
                SizedBox(height: 15),
                Text(
                  'Please enable them in your device settings:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 10),
                Text('1. Tap "Open Settings" below'),
                Text('2. Find "Permissions" or "App Permissions"'),
                Text('3. Enable Camera and Microphone'),
                Text('4. Return to the app'),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.settings),
              label: const Text('Open Settings'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.of(context).pop();
                await openAppSettings();
              },
            ),
          ],
        );
      },
    );
  }

  //! Dialog shown when permissions are denied (but not permanently)
  Future<bool> _showPermissionDeniedDialog() async {
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.videocam_off, color: Colors.red),
              SizedBox(width: 10),
              Text('Permission Denied'),
            ],
          ),
          content: const Text(
            'Camera and microphone access is needed to start or join a live stream. '
            'Without these permissions, you cannot broadcast or co-host.\n\n'
            'Would you like to grant permissions?',
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop('cancel');
              },
            ),
            TextButton(
              child: const Text('Open Settings'),
              onPressed: () {
                Navigator.of(context).pop('settings');
              },
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
              ),
              child: const Text('Try Again'),
              onPressed: () {
                Navigator.of(context).pop('retry');
              },
            ),
          ],
        );
      },
    );

    if (result == 'retry') {
      // Recursively try again
      return await requestPermissions();
    } else if (result == 'settings') {
      await openAppSettings();
      // After returning from settings, check permissions again
      var cameraStatus = await Permission.camera.status;
      var micStatus = await Permission.microphone.status;
      return cameraStatus.isGranted && micStatus.isGranted;
    }

    return false;
  }

  //! making a random number code for viewers and co-hosts
  String makeRandomCode() {
    var random = Random();
    return random.nextInt(999999).toString().padLeft(6, '0');
  }

  //! function to start hosting
  void goLiveAsHost() async {
    String channelName = channelController.text.trim();

    if (channelName.isEmpty) {
      showError('Please enter a channel name');
      return;
    }

    bool hasPermissions = await requestPermissions();
    if (!mounted) return;

    if (!hasPermissions) {
      showError('Camera and microphone permissions are required');
      return;
    }

    //! creating codes for viewers and co-hosts
    String viewerCode = makeRandomCode();
    String coHostCode = makeRandomCode();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LiveStreamScreen(
          channelName: channelName,
          role: 'host',
          viewerCode: viewerCode,
          coHostCode: coHostCode,
        ),
      ),
    );
  }

  //! Join with code
  void joinWithCode() async {
    String code = codeController.text.trim();

    if (code.isEmpty) {
      showError('Please enter the code');
      return;
    }

    //! splitting the code string
    //! format is: channelName_role_number
    List<String> parts = code.split('_');
    if (parts.length != 3) {
      showError('Code is wrong');
      return;
    }

    String channelName = parts[0];
    String type = parts[1];
    String finalRole;

    if (type == 'cohost') {
      finalRole = 'co-host';
    } else {
      finalRole = 'viewer';
    }

    //! Request permissions as co-host
    if (finalRole == 'co-host') {
      bool hasPermissions = await requestPermissions();
      if (!mounted) return;
      if (!hasPermissions) {
        showError('Camera and microphone permissions are required for co-host');
        return;
      }
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LiveStreamScreen(
          channelName: channelName,
          role: finalRole,
          viewerCode: null,
          coHostCode: null,
        ),
      ),
    );
  }

  void showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Stream'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            //! Welcome section
            const Icon(Icons.live_tv, size: 80, color: Colors.blue),
            const SizedBox(height: 20),
            const Text(
              'Welcome to Live Stream',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              'Host controls who can watch and co-host',
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 30),

            //! Host section
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Column(
                children: [
                  const Text(
                    'Start a New Stream',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: channelController,
                    decoration: InputDecoration(
                      labelText: 'Channel Name',
                      hintText: 'Create a channel name',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      prefixIcon: const Icon(Icons.tag),
                    ),
                  ),
                  const SizedBox(height: 15),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: goLiveAsHost,
                      icon: const Icon(Icons.videocam),
                      label: const Text('Start as Host'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            //! Join section
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Column(
                children: [
                  const Text(
                    'Join a Stream',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Enter the access code shared by the host',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: codeController,
                    decoration: InputDecoration(
                      labelText: 'Access Code',
                      hintText: 'Paste the code from host',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      prefixIcon: const Icon(Icons.vpn_key),
                    ),
                  ),
                  const SizedBox(height: 15),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: joinWithCode,
                      icon: const Icon(Icons.login),
                      label: const Text('Join Stream'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

