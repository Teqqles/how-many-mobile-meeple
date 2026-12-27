import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/report_error_button.dart';
import 'package:how_many_mobile_meeple/model/game_guides.dart';
import 'package:how_many_mobile_meeple/play_log/link_opener.dart';

import 'video_frame_stub.dart'
    if (dart.library.js_interop) 'video_frame_web.dart';

/// Builds what plays the video at an embed address.
typedef VideoFrameBuilder = Widget Function(Uri source);

/// Where YouTube's player for [videoId] lives. The no-cookie domain keeps
/// YouTube from setting cookies until the video plays.
Uri youTubeEmbedUrl(String videoId) => Uri.https(
  'www.youtube-nocookie.com',
  '/embed/$videoId',
  {'autoplay': '1', 'rel': '0', 'playsinline': '1'},
);

/// Opens [video], which must be a YouTube link, in a full-window player over
/// the page, so watching does not leave the app.
Future<void> showVideoPlayer(
  BuildContext context,
  GuideLink video, {
  LinkOpener openLink = openOutsideApp,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => VideoPlayerPage(video: video, openLink: openLink),
  ),
);

/// A how-to-play video filling the window, as large as fits at 16:9, with a
/// way back and a way to watch it on YouTube instead.
class VideoPlayerPage extends StatelessWidget {
  final GuideLink video;
  final LinkOpener openLink;
  final VideoFrameBuilder frameBuilder;

  const VideoPlayerPage({
    super.key,
    required this.video,
    this.openLink = openOutsideApp,
    this.frameBuilder = buildVideoFrame,
  });

  @override
  Widget build(BuildContext context) {
    final videoId = video.youTubeId;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(
          key: const ValueKey('video-player-close'),
          icon: const Icon(Icons.close),
          tooltip: 'Close video',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          video.detail ?? 'How to play',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            key: const ValueKey('video-player-open-outside'),
            icon: const Icon(Icons.open_in_new),
            tooltip: video.source == null
                ? 'Watch on YouTube'
                : 'Watch on YouTube · ${video.source}',
            onPressed: () => openLink(video.url),
          ),
        ],
      ),
      bottomNavigationBar: Theme(
        data: ThemeData.dark(),
        child: ReportErrorBar(
          subject: ReportSubject('how-to-play video', video.url),
          openLink: openLink,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: videoId == null
                ? const SizedBox.shrink()
                : frameBuilder(youTubeEmbedUrl(videoId)),
          ),
        ),
      ),
    );
  }
}
