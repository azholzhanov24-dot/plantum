import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import '../models/greenhouse_state.dart';
import '../models/plant_slot_model.dart';
import 'plant_slot_card.dart';

class GreenhouseWebView extends StatefulWidget {
  const GreenhouseWebView({super.key});

  @override
  State<GreenhouseWebView> createState() => _GreenhouseWebViewState();
}

class _GreenhouseWebViewState extends State<GreenhouseWebView> {
  late final html.IFrameElement _iframeElement;
  final String _viewType = 'greenhouse-html-view';
  final PlantSlotStore _slotStore = PlantSlotStore();
  StreamSubscription<html.MessageEvent>? _messageSubscription;
  bool _isSenderAttached = false;
  bool _isOverlayOpen = false;

  @override
  void initState() {
    super.initState();

    _iframeElement = html.IFrameElement()
      ..src = 'assets/images/greenhouse.html'
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%';

    // ignore: undefined_prefixed_name
    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _iframeElement,
    );

    _messageSubscription = html.window.onMessage.listen((html.MessageEvent event) {
      try {
        final rawData = event.data;
        final Map<String, dynamic> data = rawData is String
            ? jsonDecode(rawData) as Map<String, dynamic>
            : Map<String, dynamic>.from(rawData as Map);

        if (data['action'] == 'OPEN_PLANT_MODAL') {
          if (_isOverlayOpen) {
            print("🔒 Карточка слота уже открыта — игнорируем клик по другому слоту");
            return;
          }

          final rawSlotId = data['slotId'];
          final int slotId = rawSlotId is int
              ? rawSlotId
              : int.tryParse(rawSlotId?.toString() ?? '') ?? 1;

          print("📥 Получен клик по слоту #$slotId из 3D");
          if (mounted) {
            _openSlotOverlay(slotId);
          }
        }
      } catch (_) {
        // Игнорируем другие сообщения браузера/расширений
      }
    });
  }

  @override
  void dispose() {
    _messageSubscription?.cancel();
    _slotStore.dispose();
    super.dispose();
  }

  Future<void> _openSlotOverlay(int slotId) async {
    if (_isOverlayOpen || !mounted) return;
    _isOverlayOpen = true;

    try {
      await showGeneralDialog(
        context: context,
        barrierDismissible: false,
        barrierLabel: 'SlotOverlay',
        pageBuilder: (dialogContext, _, __) {
          return PlantSlotOverlay(
            slotId: slotId,
            existingPlant: _slotStore.getPlant(slotId),
            initialImageBytes: _slotStore.getDraftImage(slotId),
            onImagePicked: (bytes) {
              setState(() {
                _slotStore.saveDraftImage(slotId, bytes);
              });
            },
            onClose: () => Navigator.of(dialogContext).pop(),
            onSave: (newData) {
              setState(() {
                _slotStore.savePlant(newData);
              });

              final payload = jsonEncode({
                'action': 'SPAWN_PLANT',
                'slotId': newData.slotId,
                'name': newData.name,
              });
              _iframeElement.contentWindow?.postMessage(payload, '*');

              print("💾 Сохранено для слота #$slotId: ${newData.name}");
            },
          );
        },
      );
    } finally {
      if (mounted) {
        _isOverlayOpen = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isSenderAttached) {
      _isSenderAttached = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final controller = GreenhouseScope.of(context);

        controller.setIframeSender((action, value) {
          final message = '{"action": "$action", "value": $value}';

          if (_iframeElement.contentWindow != null) {
            _iframeElement.contentWindow?.postMessage(message, '*');
            print("📤 Успешно отправлено в 3D-сцену: $message");
          } else {
            print("⚠️ Ошибка: contentWindow у iframe недоступно");
          }
        });
      });
    }

    return HtmlElementView(viewType: _viewType);
  }
}