import 'dart:typed_data';
import 'package:flutter/material.dart';

class PlantSlotData {
  final int slotId;
  final String name;
  final String seedingDate;
  final double humidityPercent;
  final double soilMoisturePercent;
  final String? imageUrl;
  final Uint8List? imageBytes;

  const PlantSlotData({
    required this.slotId,
    required this.name,
    required this.seedingDate,
    required this.humidityPercent,
    required this.soilMoisturePercent,
    this.imageUrl,
    this.imageBytes,
  });

  PlantSlotData copyWith({
    int? slotId,
    String? name,
    String? seedingDate,
    double? humidityPercent,
    double? soilMoisturePercent,
    String? imageUrl,
    Uint8List? imageBytes,
  }) {
    return PlantSlotData(
      slotId: slotId ?? this.slotId,
      name: name ?? this.name,
      seedingDate: seedingDate ?? this.seedingDate,
      humidityPercent: humidityPercent ?? this.humidityPercent,
      soilMoisturePercent: soilMoisturePercent ?? this.soilMoisturePercent,
      imageUrl: imageUrl ?? this.imageUrl,
      imageBytes: imageBytes ?? this.imageBytes,
    );
  }
}

class PlantSlotStore extends ChangeNotifier {
  final Map<int, PlantSlotData> _slots = {};
  final Map<int, Uint8List> _draftImages = {};

  PlantSlotData? getPlant(int slotId) {
    final plant = _slots[slotId];
    if (plant == null) return null;
    final draftBytes = _draftImages[slotId];
    if (draftBytes != null && plant.imageBytes == null) {
      return plant.copyWith(imageBytes: draftBytes);
    }
    return plant;
  }

  Uint8List? getDraftImage(int slotId) =>
      _draftImages[slotId] ?? _slots[slotId]?.imageBytes;

  void saveDraftImage(int slotId, Uint8List bytes) {
    _draftImages[slotId] = bytes;
    final existing = _slots[slotId];
    if (existing != null) {
      _slots[slotId] = existing.copyWith(imageBytes: bytes);
    }
    notifyListeners();
  }

  void savePlant(PlantSlotData data) {
    final bytes = data.imageBytes ?? _draftImages[data.slotId];
    if (bytes != null) {
      _draftImages[data.slotId] = bytes;
    }
    _slots[data.slotId] = data.copyWith(imageBytes: bytes);
    notifyListeners();
  }

  void clearSlot(int slotId) {
    _slots.remove(slotId);
    _draftImages.remove(slotId);
    notifyListeners();
  }
}