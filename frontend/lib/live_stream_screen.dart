//! Live Stream Screen
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:share_plus/share_plus.dart';

// Agora App ID
String get appId => dotenv.env['APP_ID'] ?? '';

class LiveStreamScreen extends StatefulWidget {
  final String channelName;
  final String role;
  final String? viewerCode;
  final String? coHostCode;

  const LiveStreamScreen({
    super.key,
    required this.channelName,
    required this.role,
    this.viewerCode,
    this.coHostCode,
  });

  @override
  State<LiveStreamScreen> createState() => _LiveStreamScreenState();
}

class _LiveStreamScreenState extends State<LiveStreamScreen> {
  late RtcEngine agoraRtcEngine;
  bool isJoined = false;
  bool isMuted = false;
  bool isVideoOff = false;
  bool readyToShow = false;
  int? remoteUid;
  final List<int> allUsers = [];
  int totalUserCount = 0;  // Total users in channel (from onRtcStats)
  int broadcasterCount = 1; // Number of broadcasters (host + co-hosts), starts with 1 (self)

  @override
  void initState() {
    super.initState();
    initAgora();
  }

  //! Initialize Agora RTC
  Future<void> initAgora() async {
    agoraRtcEngine = createAgoraRtcEngine();
    await agoraRtcEngine.initialize(RtcEngineContext(appId: appId));

    agoraRtcEngine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          setState(() {
            isJoined = true;
          });
          debugPrint('Joined channel: ${connection.channelId}');
        },
        onUserJoined: (connection, rUid, elapsed) {
          setState(() {
            if (!allUsers.contains(rUid)) {
              allUsers.add(rUid);
              broadcasterCount = allUsers.length + 1; // +1 for self
            }
            remoteUid = rUid;
          });
          debugPrint('Broadcaster joined: $rUid, total broadcasters: $broadcasterCount');
        },
        onUserOffline: (connection, rUid, reason) {
          setState(() {
            allUsers.remove(rUid);
            broadcasterCount = allUsers.length + 1; // +1 for self
            if (remoteUid == rUid) {
              remoteUid = allUsers.isNotEmpty ? allUsers.first : null;
            }
          });
          debugPrint('Broadcaster left: $rUid, total broadcasters: $broadcasterCount');
        },
        onError: (err, msg) {
          debugPrint('Error happened: $err - $msg');
        },
        onRtcStats: (connection, stats) {
          int total = stats.userCount ?? 0;
          if (totalUserCount != total) {
            setState(() {
              totalUserCount = total;
            });
            // Viewer count = total users - broadcasters
            int viewerCount = total - broadcasterCount;
            if (viewerCount < 0) viewerCount = 0;
            debugPrint('Stats update - Total: $total, Broadcasters: $broadcasterCount, Viewers: $viewerCount');
          }
        },
      ),
    );

    await agoraRtcEngine.setChannelProfile(
      ChannelProfileType.channelProfileLiveBroadcasting,
    );
    await agoraRtcEngine.enableVideo();

    //! role settings
    if (widget.role == 'viewer') {
      await agoraRtcEngine.setClientRole(
        role: ClientRoleType.clientRoleAudience,
        options: const ClientRoleOptions(
          // This makes audience visible in user count
          audienceLatencyLevel: AudienceLatencyLevelType.audienceLatencyLevelLowLatency,
        ),
      );
      await agoraRtcEngine.enableLocalVideo(false);
    } else {
      await agoraRtcEngine.setClientRole(
        role: ClientRoleType.clientRoleBroadcaster,
      );
      await agoraRtcEngine.enableVideo();
      await agoraRtcEngine.startPreview();

      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => readyToShow = true);
      });
    }

    await agoraRtcEngine.joinChannel(
      token: '',
      channelId: widget.channelName,
      uid: 0,
      options: const ChannelMediaOptions(),
    );
  }

  void doShareView() {
    var str = '${widget.channelName}_viewer_${widget.viewerCode}';
    Share.share('Use this code to watch: \n$str');
  }

  void doShareHost() {
    var str = '${widget.channelName}_cohost_${widget.coHostCode}';
    Share.share('Use this code to co-host: \n$str');
  }

  void doCopyView() {
    var str = '${widget.channelName}_viewer_${widget.viewerCode}';
    Clipboard.setData(ClipboardData(text: str));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Copied!')));
  }

  void doCopyHost() {
    var str = '${widget.channelName}_cohost_${widget.coHostCode}';
    Clipboard.setData(ClipboardData(text: str));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Copied!')));
  }

  void openShareMenu() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Share Codes',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 20),

            //! Viewer part
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Viewer Code',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Text('${widget.channelName}_viewer_${widget.viewerCode}'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          Navigator.pop(context);
                          doCopyView();
                        },
                        child: const Text("Copy"),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(context);
                          doShareView();
                        },
                        child: const Text("Share"),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 15),

            // Co-Host Code Section
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Co-Host Code',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Text('${widget.channelName}_cohost_${widget.coHostCode}'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          Navigator.pop(context);
                          doCopyHost();
                        },
                        child: const Text("Copy"),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(context);
                          doShareHost();
                        },
                        child: const Text("Share"),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void switchMute() {
    setState(() => isMuted = !isMuted);
    agoraRtcEngine.muteLocalAudioStream(isMuted);
  }

  void switchVideoCam() {
    setState(() => isVideoOff = !isVideoOff);
    agoraRtcEngine.muteLocalVideoStream(isVideoOff);
  }

  Future<void> exit() async {
    await agoraRtcEngine.leaveChannel();
    await agoraRtcEngine.release();
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  void dispose() {
    agoraRtcEngine.leaveChannel();
    agoraRtcEngine.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('${widget.channelName} - ${widget.role.toUpperCase()}'),
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        actions: [
          if (widget.role == 'host')
            IconButton(icon: const Icon(Icons.share), onPressed: openShareMenu),
        ],
      ),
      body: Stack(
        children: [
          makeVideoArea(),

          if (!isJoined && !readyToShow)
            const Center(
              child: Text('Loading...', style: TextStyle(color: Colors.white)),
            ),

          //! Buttons
          Positioned(bottom: 30, left: 0, right: 0, child: bottomButtons()),

          //! Status indicator
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'LIVE',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),

          //! Role indicator
          Positioned(
            top: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: widget.role == 'host'
                    ? Colors.blue
                    : widget.role == 'co-host'
                    ? Colors.green
                    : Colors.orange,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.role == 'host'
                        ? Icons.star
                        : widget.role == 'co-host'
                        ? Icons.person_add
                        : Icons.visibility,
                    color: Colors.white,
                    size: 14,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    widget.role.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 10),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget makeVideoArea() {
    debugPrint(
      'Building video views - role: ${widget.role}, remoteUid: $remoteUid, allUsers: $allUsers',
    );

    //! Viewer: Show all broadcasters in split screen
    if (widget.role == 'viewer') {
      if (allUsers.isEmpty) {
        return const Center(
          child: Text(
            'Waiting for stream...',
            style: TextStyle(color: Colors.white),
          ),
        );
      } else if (allUsers.length == 1) {
        //! Only one broadcaster - show full screen
        return SizedBox.expand(
          child: AgoraVideoView(
            controller: VideoViewController.remote(
              rtcEngine: agoraRtcEngine,
              canvas: VideoCanvas(uid: allUsers[0]),
              connection: RtcConnection(channelId: widget.channelName),
            ),
          ),
        );
      } else {
        //! Multiple broadcasters - show split screen (Instagram style)
        return Column(
          children: [
            //! Top half - First broadcaster (Host)
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Colors.white, width: 1)),
                ),
                child: AgoraVideoView(
                  controller: VideoViewController.remote(
                    rtcEngine: agoraRtcEngine,
                    canvas: VideoCanvas(uid: allUsers[0]),
                    connection: RtcConnection(channelId: widget.channelName),
                  ),
                ),
              ),
            ),
            //! Bottom half - Second broadcaster (Co-Host)
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: AgoraVideoView(
                  controller: VideoViewController.remote(
                    rtcEngine: agoraRtcEngine,
                    canvas: VideoCanvas(uid: allUsers[1]),
                    connection: RtcConnection(channelId: widget.channelName),
                  ),
                ),
              ),
            ),
          ],
        );
      }
    } else {
      //! Host/Co-Host: Show split screen when remote user joins
      if (remoteUid == null) {
        //! No remote user - show only local video (full screen)
        if (!isVideoOff) {
          return SizedBox.expand(
            child: AgoraVideoView(
              controller: VideoViewController(
                rtcEngine: agoraRtcEngine,
                canvas: const VideoCanvas(uid: 0),
              ),
            ),
          );
        } else {
          return const Center(
            child: Text("Camera Off", style: TextStyle(color: Colors.white)),
          );
        }
      } else {
        //! Remote user joined - show split screen (Instagram style)
        return Column(
          children: [
            //! Top half - Local video (Me)
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Colors.white, width: 1)),
                ),
                child: isVideoOff
                    ? const Center(
                        child: Text("Camera Off", style: TextStyle(color: Colors.white)),
                      )
                    : AgoraVideoView(
                        controller: VideoViewController(
                          rtcEngine: agoraRtcEngine,
                          canvas: const VideoCanvas(uid: 0),
                        ),
                      ),
              ),
            ),
            //! Bottom half - Remote video (Co-Host/Host)
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: AgoraVideoView(
                  controller: VideoViewController.remote(
                    rtcEngine: agoraRtcEngine,
                    canvas: VideoCanvas(uid: remoteUid!),
                    connection: RtcConnection(channelId: widget.channelName),
                  ),
                ),
              ),
            ),
          ],
        );
      }
    }
  }

  Widget bottomButtons() {
    if (widget.role == 'viewer') {
      return Center(
        child: FloatingActionButton(
          heroTag: 'leave_viewer',
          onPressed: exit,
          backgroundColor: Colors.red,
          child: const Icon(Icons.call_end, color: Colors.white),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FloatingActionButton(
          heroTag: 'mute',
          onPressed: switchMute,
          backgroundColor: isMuted ? Colors.red : Colors.white24,
          child: Icon(isMuted ? Icons.mic_off : Icons.mic, color: Colors.white),
        ),
        const SizedBox(width: 20),
        FloatingActionButton(
          heroTag: 'leave',
          onPressed: exit,
          backgroundColor: Colors.red,
          child: const Icon(Icons.call_end, color: Colors.white),
        ),
        const SizedBox(width: 20),
        FloatingActionButton(
          heroTag: 'video',
          onPressed: switchVideoCam,
          backgroundColor: isVideoOff ? Colors.red : Colors.white24,
          child: Icon(
            isVideoOff ? Icons.videocam_off : Icons.videocam,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}
