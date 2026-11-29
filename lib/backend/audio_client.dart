import 'package:youtube_explode_dart/youtube_explode_dart.dart';

// Current upstream extraction profile. Older Android profiles return preview-
// length media URLs that reject later byte ranges even when initial audio works.
// Reference: yt-dlp/yt_dlp/extractor/youtube/_base.py (2026-11-29).
const audioClient = YoutubeApiClient({
  'context': {
    'client': {
      'clientName': 'VISIONOS',
      'clientVersion': '1.02',
      'deviceMake': 'Apple',
      'deviceModel': 'RealityDevice17,1',
      'userAgent':
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15',
      'osName': 'visionOS',
      'osVersion': '26.5.23O471',
      'hl': 'en',
    },
  },
}, 'https://www.youtube.com/youtubei/v1/player?prettyPrint=false');
