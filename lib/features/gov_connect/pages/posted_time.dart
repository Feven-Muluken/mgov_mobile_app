   import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/features/gov_connect/models/content_parser.dart';

/// "Posted 3 hours ago · Nov 26, 2026", kept up to date while it is on screen.
class PostedTime extends StatefulWidget {
  final DateTime publishedAt;
  final TextStyle? style;

  const PostedTime({super.key, required this.publishedAt, this.style});

  @override
  State<PostedTime> createState() => _PostedTimeState();
}

class _PostedTimeState extends State<PostedTime> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final span = formatTimeSpan(widget.publishedAt, DateTime.now());
    return Text(
      '${context.strings.postedTime(span)} · ${formatDate(widget.publishedAt.toLocal())}',
      style: widget.style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
