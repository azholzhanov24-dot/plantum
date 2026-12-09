import 'dart:convert';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import '../models/greenhouse_state.dart';

class GreenhouseWebView extends StatefulWidget {
  const GreenhouseWebView({super.key});

  @override
  State<GreenhouseWebView> createState() => _GreenhouseWebViewState();
}

class _GreenhouseWebViewState extends State<GreenhouseWebView> {
  late final html.IFrameElement _iframeElement;
  final String _viewType = 'greenhouse-html-view';
  html.EventStreamSubscription<html.MessageEvent>? _messageSubscription;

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

    // Слушаем клики и сообщения из 3D-сцены (iframe)
    _messageSubscription = html.window.onMessage.listen((html.MessageEvent event) {
      try {
        final data = jsonDecode(event.data);
        if (data['action'] == 'OPEN_PLANT_MODAL') {
          final slotId = data['slotId'] ?? 1;
          print("📥 Получен клик по слоту #$slotId из 3D");
          _showPlantDialog(slotId);
        }
      } catch (e) {
        // Игнорируем другие системные сообщения браузера
      }
    });
  }

  @override
  void dispose() {
    _messageSubscription?.cancel();
    super.dispose();
  }

  // Модальное окно для ввода параметров растения
  void _showPlantDialog(int slotId) {
    final nameController = TextEditingController();
    final infoController = TextEditingController();
    final humidityController = TextEditingController();
    final soilMoistureController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Слот #$slotId: Параметры растения'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Имя растения (например, Томаты)'),
              ),
              TextField(
                controller: infoController,
                decoration: const InputDecoration(labelText: 'Общая информация'),
              ),
              TextField(
                controller: humidityController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Влажность воздуха (%)'),
              ),
              TextField(
                controller: soilMoistureController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Влажность почвы (Soil Moisture)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () {
              // Здесь в дальнейшем будет сохранение в Supabase
              print("Сохранено растение: ${nameController.text}");
              Navigator.pop(context);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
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

    return HtmlElementView(viewType: _viewType);
  }
}