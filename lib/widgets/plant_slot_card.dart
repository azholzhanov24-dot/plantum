import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/plant_slot_model.dart';

enum _SlotCardMode {
  addingEmpty, // Adding new plant: карточка с "+"
  creatingForm, // New plant: поля Name и Date of the seeding
  aboutPlant, // About plant: просмотр полей и процентов
}

class PlantSlotOverlay extends StatefulWidget {
  final int slotId;
  final PlantSlotData? existingPlant;
  final Uint8List? initialImageBytes;
  final ValueChanged<Uint8List>? onImagePicked;
  final ValueChanged<PlantSlotData> onSave;
  final VoidCallback onClose;

  const PlantSlotOverlay({
    super.key,
    required this.slotId,
    required this.existingPlant,
    this.initialImageBytes,
    this.onImagePicked,
    required this.onSave,
    required this.onClose,
  });

  @override
  State<PlantSlotOverlay> createState() => _PlantSlotOverlayState();
}

class _PlantSlotOverlayState extends State<PlantSlotOverlay> {
  late _SlotCardMode _mode;
  late final TextEditingController _nameController;
  late final TextEditingController _dateController;
  late final TextEditingController _humidityController;
  late final TextEditingController _soilMoistureController;

  Uint8List? _selectedImageBytes;
  String? _nameError;
  String? _dateError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingPlant;
    _mode = existing != null ? _SlotCardMode.aboutPlant : _SlotCardMode.addingEmpty;
    _selectedImageBytes = existing?.imageBytes ?? widget.initialImageBytes;

    _nameController = TextEditingController(text: existing?.name ?? '');
    _dateController = TextEditingController(text: existing?.seedingDate ?? '');
    _humidityController = TextEditingController(
      text: existing != null ? existing.humidityPercent.toStringAsFixed(0) : '65',
    );
    _soilMoistureController = TextEditingController(
      text: existing != null ? existing.soilMoisturePercent.toStringAsFixed(0) : '55',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _dateController.dispose();
    _humidityController.dispose();
    _soilMoistureController.dispose();
    super.dispose();
  }

  void _applyPickedImage(Uint8List bytes) {
    setState(() {
      _selectedImageBytes = bytes;
    });
    widget.onImagePicked?.call(bytes);
  }

  Future<void> _pickFromGalleryWeb() async {
    final completer = Completer<Uint8List?>();
    final input = html.FileUploadInputElement()
      ..accept = 'image/*'
      ..multiple = false;

    input.onChange.listen((_) {
      final files = input.files;
      if (files == null || files.isEmpty) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }

      final reader = html.FileReader();
      reader.onLoadEnd.listen((_) {
        final result = reader.result;
        if (result is ByteBuffer) {
          if (!completer.isCompleted) completer.complete(Uint8List.view(result));
        } else if (result is Uint8List) {
          if (!completer.isCompleted) completer.complete(result);
        } else {
          if (!completer.isCompleted) completer.complete(null);
        }
      });
      reader.onError.listen((_) {
        if (!completer.isCompleted) completer.complete(null);
      });
      reader.readAsArrayBuffer(files.first);
    });

    input.click();
    final bytes = await completer.future;
    if (bytes != null && mounted) {
      _applyPickedImage(bytes);
    }
  }

  Future<void> _openCameraOption() async {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('В браузере выберите фото с камеры или из галереи'),
        duration: Duration(seconds: 2),
      ),
    );
    await _pickFromGalleryWeb();
  }

  Future<void> _showImageSourceSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFFE5E5E5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined, color: Colors.black),
                  title: const Text('Камера'),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await _openCameraOption();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined, color: Colors.black),
                  title: const Text('Галерея'),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await _pickFromGalleryWeb();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _normalizePlantName(String raw) {
    final lettersAndSpaces = raw.replaceAll(RegExp(r'[^A-Za-zА-Яа-яЁё\s]'), ' ');
    final words = lettersAndSpaces
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length > 16) {
      return words.take(16).join(' ');
    }
    return words.join(' ');
  }

  bool _isValidDdMmYy(String value) {
    final match = RegExp(r'^(\d{2})\.(\d{2})\.(\d{2})$').firstMatch(value);
    if (match == null) return false;

    final day = int.tryParse(match.group(1)!) ?? 0;
    final month = int.tryParse(match.group(2)!) ?? 0;
    final yearTwoDigit = int.tryParse(match.group(3)!) ?? -1;

    if (month < 1 || month > 12 || day < 1 || day > 31 || yearTwoDigit < 0) {
      return false;
    }

    final fullYear = 2000 + yearTwoDigit;
    final date = DateTime(fullYear, month, day);
    return date.year == fullYear && date.month == month && date.day == day;
  }

  void _handleSave() {
    final cleanedName = _normalizePlantName(_nameController.text);
    final rawDate = _dateController.text.trim();

    String? nameErr;
    String? dateErr;

    if (cleanedName.isEmpty) {
      nameErr = 'Введите имя только буквами (до 16 слов)';
    } else {
      _nameController.text = cleanedName;
    }

    if (!_isValidDdMmYy(rawDate)) {
      dateErr = 'Формат строго dd.mm.yy (например, 10.12.26)';
    }

    setState(() {
      _nameError = nameErr;
      _dateError = dateErr;
    });

    if (nameErr != null || dateErr != null) return;

    final data = PlantSlotData(
      slotId: widget.slotId,
      name: cleanedName,
      seedingDate: rawDate,
      humidityPercent: double.tryParse(_humidityController.text.trim()) ?? 0,
      soilMoisturePercent: double.tryParse(_soilMoistureController.text.trim()) ?? 0,
      imageUrl: widget.existingPlant?.imageUrl,
      imageBytes: _selectedImageBytes ??
          widget.existingPlant?.imageBytes ??
          widget.initialImageBytes,
    );

    widget.onSave(data);
    setState(() {
      _mode = _SlotCardMode.aboutPlant;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isCompactEmpty = _mode == _SlotCardMode.addingEmpty;

    return Material(
      color: Colors.black38,
      child: Center(
        child: Container(
          width: isCompactEmpty ? 280 : 320,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFFD3D3D3),
            borderRadius: BorderRadius.circular(36),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopHeader(),
              const SizedBox(height: 12),
              if (_mode == _SlotCardMode.addingEmpty) _buildAddingEmptyBody(),
              if (_mode == _SlotCardMode.creatingForm) _buildNewPlantForm(),
              if (_mode == _SlotCardMode.aboutPlant) _buildAboutPlantBody(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
    final showImagePlaceholder = _mode != _SlotCardMode.addingEmpty;
    final activeBytes = _selectedImageBytes ??
        widget.existingPlant?.imageBytes ??
        widget.initialImageBytes;

    return Row(
      mainAxisAlignment:
          showImagePlaceholder ? MainAxisAlignment.spaceBetween : MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showImagePlaceholder)
          InkWell(
            onTap: _showImageSourceSheet,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              width: 84,
              height: 84,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFF9E9E9E),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.black, width: 2.5),
              ),
              child: activeBytes != null
                  ? Image.memory(
                      activeBytes,
                      fit: BoxFit.cover,
                    )
                  : const Icon(
                      Icons.image_outlined,
                      size: 42,
                      color: Colors.black,
                    ),
            ),
          ),
        IconButton(
          onPressed: widget.onClose,
          icon: const Icon(Icons.logout, size: 28, color: Color(0xFF757575)),
          tooltip: 'Закрыть',
        ),
      ],
    );
  }

  Widget _buildAddingEmptyBody() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            setState(() {
              _nameError = null;
              _dateError = null;
              _mode = _SlotCardMode.creatingForm;
            });
          },
          child: Container(
            width: 88,
            height: 88,
            decoration: const BoxDecoration(
              color: Color(0xFF9E9E9E),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0E0E0),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.add, size: 28, color: Color(0xFF9E9E9E)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNewPlantForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Name of the plant',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black),
        ),
        const SizedBox(height: 8),
        _pillField(
          _nameController,
          hint: 'Letters only, up to 16 words',
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-zА-Яа-яЁё\s]')),
            _MaxWordsFormatter(16),
          ],
          onChanged: (_) {
            if (_nameError != null) {
              setState(() => _nameError = null);
            }
          },
        ),
        if (_nameError != null) ...[
          const SizedBox(height: 4),
          Text(
            _nameError!,
            style: const TextStyle(fontSize: 12, color: Color(0xFFB00020)),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'Date of the seeding',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black),
        ),
        const SizedBox(height: 8),
        _pillField(
          _dateController,
          hint: 'dd.mm.yy',
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
            _DdMmYyDotFormatter(),
          ],
          onChanged: (_) {
            if (_dateError != null) {
              setState(() => _dateError = null);
            }
          },
        ),
        if (_dateError != null) ...[
          const SizedBox(height: 4),
          Text(
            _dateError!,
            style: const TextStyle(fontSize: 12, color: Color(0xFFB00020)),
          ),
        ],
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _handleSave,
            child: const Text('Save'),
          ),
        ),
      ],
    );
  }

  Widget _buildAboutPlantBody() {
    final plant = widget.existingPlant;
    final name = plant?.name ?? _nameController.text;
    final seedingDate = plant?.seedingDate ?? _dateController.text;
    final humidity = plant?.humidityPercent.toStringAsFixed(0) ?? _humidityController.text;
    final soilMoisture =
        plant?.soilMoisturePercent.toStringAsFixed(0) ?? _soilMoistureController.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Name of the plant',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black),
        ),
        const SizedBox(height: 6),
        _pillValue(name),
        const SizedBox(height: 12),
        const Text(
          'Date of the seeding',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black),
        ),
        const SizedBox(height: 6),
        _pillValue(seedingDate),
        const SizedBox(height: 12),
        const Text(
          'Percentage of humidity',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            SizedBox(width: 96, child: _pillValue(humidity)),
            const SizedBox(width: 10),
            const Text('%', style: TextStyle(fontSize: 22, color: Colors.black)),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Percentage of soil mosture',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            SizedBox(width: 96, child: _pillValue(soilMoisture)),
            const SizedBox(width: 10),
            const Text('%', style: TextStyle(fontSize: 22, color: Colors.black)),
          ],
        ),
      ],
    );
  }

  Widget _pillField(
    TextEditingController controller, {
    required String hint,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    ValueChanged<String>? onChanged,
  }) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFB0B0B0),
        borderRadius: BorderRadius.circular(20),
      ),
      alignment: Alignment.centerLeft,
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        onChanged: onChanged,
        style: const TextStyle(color: Colors.black, fontSize: 14),
        decoration: InputDecoration.collapsed(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.black54, fontSize: 13),
        ),
      ),
    );
  }

  Widget _pillValue(String value) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFB0B0B0),
        borderRadius: BorderRadius.circular(20),
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.black87, fontSize: 14, fontWeight: FontWeight.w500),
      ),
    );
  }
}

class _MaxWordsFormatter extends TextInputFormatter {
  final int maxWords;

  _MaxWordsFormatter(this.maxWords);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final trimmedStart = newValue.text.trimLeft();
    if (trimmedStart.isEmpty) {
      return newValue.copyWith(
        text: '',
        selection: const TextSelection.collapsed(offset: 0),
      );
    }

    final words = trimmedStart.split(RegExp(r'\s+'));
    if (words.length <= maxWords) {
      return newValue;
    }

    return oldValue;
  }
}

class _DdMmYyDotFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitsOnly = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clamped = digitsOnly.length > 6 ? digitsOnly.substring(0, 6) : digitsOnly;

    final buffer = StringBuffer();
    for (int i = 0; i < clamped.length; i++) {
      if (i == 2 || i == 4) {
        buffer.write('.');
      }
      buffer.write(clamped[i]);
    }

    final formatted = buffer.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}