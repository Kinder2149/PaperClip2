// lib/widgets/indicators/notification_widgets.dart
import 'package:flutter/material.dart';
import '../../models/event_system.dart';
import 'dart:async';
import 'package:paperclip2/constants/game_config.dart'; // Importé depuis constants au lieu de models

class AnimatedNotificationOverlay extends StatefulWidget {
  final NotificationEvent event;
  final VoidCallback onDismiss;

  /// Temps d'affichage ; à défaut, celui du type d'événement.
  final Duration? duration;

  /// Distance au haut de la zone de jeu.
  final double top;

  const AnimatedNotificationOverlay({
    Key? key,
    required this.event,
    required this.onDismiss,
    this.duration,
    this.top = 10,
  }) : super(key: key);

  @override
  _AnimatedNotificationOverlayState createState() => _AnimatedNotificationOverlayState();
}

class _AnimatedNotificationOverlayState extends State<AnimatedNotificationOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _slideAnimation;
  late Animation<double> _fadeAnimation;
  Timer? _autoHideTimer;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _setupAutoHide();
  }

  void _setupAnimations() {
    _controller = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _slideAnimation = Tween<double>(
      begin: -100.0,
      end: 0.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    ));

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    ));

    _controller.forward();
  }

  void _setupAutoHide() {
    _autoHideTimer = Timer(
      widget.duration ?? Duration(seconds: widget.event.type == EventType.LEVEL_UP ? 5 : 3),
      _hideNotification,
    );
  }

  void _hideNotification() {
    _autoHideTimer?.cancel();
    _controller.reverse().then((_) {
      if (mounted) {
        widget.onDismiss();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _autoHideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Positioned(
          top: MediaQuery.of(context).padding.top + widget.top + _slideAnimation.value,
          right: 10,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap: widget.event.additionalData?['crisisEvent'] != null
                    ? () => _showCrisisGuide(context, widget.event)
                    : _hideNotification,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: MediaQuery.of(context).size.width * 0.9,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _getNotificationColor(widget.event).withOpacity(0.95),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(
                        widget.event.icon ?? Icons.notifications,
                        color: Colors.white,
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.event.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (widget.event.description.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                widget.event.description,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            if (widget.event.occurrences > 1)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${widget.event.occurrences} occurrences',
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            if (widget.event.additionalData?['crisisEvent'] != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'Touche pour voir le guide',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.8),
                                    fontSize: 12,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _hideNotification,
                        child: Icon(
                          Icons.close,
                          size: 20,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showCrisisGuide(BuildContext context, NotificationEvent event) {
    final crisisEvent = MarketEvent.values[event.additionalData!['crisisEvent']];
    final guide = EventManager.instance.getGuideForCrisis(crisisEvent);

    if (guide == null) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(guide.icon, color: guide.color),
            const SizedBox(width: 8),
            Text(guide.title),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(guide.description),
              const SizedBox(height: 16),
              ...guide.steps.map((step) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(step),
              )),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
  }

  Color _getNotificationColor(NotificationEvent event) {
    if (event.additionalData?['crisisEvent'] != null) {
      final crisisEvent = MarketEvent.values[event.additionalData!['crisisEvent']];
      final guide = EventManager.instance.getGuideForCrisis(crisisEvent);
      if (guide != null) {
        return guide.color;
      }
    }
    return _getPriorityColor(event.priority);
  }
}

  Color _getPriorityColor(NotificationPriority priority) {
    switch (priority) {
      case NotificationPriority.LOW:
        return Colors.grey[700]!;
      case NotificationPriority.MEDIUM:
        return Colors.blue[600]!;
      case NotificationPriority.HIGH:
        return Colors.orange[800]!;
      case NotificationPriority.CRITICAL:
        return Colors.red[700]!;
    }
  }
