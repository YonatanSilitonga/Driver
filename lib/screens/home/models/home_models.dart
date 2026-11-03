import 'package:flutter/material.dart';

class SellerDummy {
  final String id;
  final String name;
  final String address;
  final String phone;
  final int estimatedAwb;
  final int totalKoli;
  final String jenisStop;
  final int urutan;
  final double? latitude;
  final double? longitude;
  final bool isImplant;

  const SellerDummy({
    required this.id,
    required this.name,
    required this.address,
    required this.phone,
    required this.estimatedAwb,
    required this.totalKoli,
    this.jenisStop = 'seller',
    this.urutan = 0,
    this.latitude,
    this.longitude,
    this.isImplant = false,
  });
}

class CompletedStop {
  final SellerDummy seller;
  final int actualAwb;
  final int actualKoli;
  final int actualEcer;
  final int actualHighValue;
  final int totalDurationSeconds;
  final Map<TripStage, int> stageDurations;

  CompletedStop({
    required this.seller,
    required this.actualAwb,
    required this.actualKoli,
    required this.actualEcer,
    required this.actualHighValue,
    required this.totalDurationSeconds,
    required this.stageDurations,
  });
}

class TimelineStep {
  final String title;
  final String subtitle;
  final IconData icon;
  final int segIndex;
  final int stageIndex;

  const TimelineStep({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.segIndex,
    required this.stageIndex,
  });
}

enum TripStage {
  loadingGoods(
    'Bongkar Muat Barang',
    'Mengisi jumlah koli di [Nama Seller]',
    Icons.inventory_2_outlined,
  ),
  enRoute(
    'Menuju Seller',
    'Sedang dalam perjalanan menuju lokasi tujuan',
    Icons.navigation_outlined,
  ),
  arrived(
    'Tiba di Seller',
    'Truk telah sampai di titik lokasi tujuan',
    Icons.location_on_outlined,
  ),
  completed(
    'Selesai',
    'Seluruh rangkaian penjemputan selesai',
    Icons.check_circle_outline,
  );

  final String title;
  final String subtitle;
  final IconData icon;
  const TripStage(this.title, this.subtitle, this.icon);
}

