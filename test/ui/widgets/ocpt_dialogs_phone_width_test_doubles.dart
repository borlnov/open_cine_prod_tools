// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_image_rights_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';

/// Load the app's own UI font, the square glyphs of the test font measuring about twice as wide.
Future<void> loadUiFont() async {
  final loader = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final bytes = File('assets/fonts/roboto/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

/// Twelve shooting days, to make the lists of days long.
final phoneDays = [
  for (var i = 1; i <= 12; i++)
    OcptShootingDay(
      id: 'day-$i',
      date: DateTime(2026, 9, i),
      dayNumber: i,
      status: OcptShootingDayStatus.planned,
      crewNote: '',
      weatherNote: '',
      notes: '',
    ),
];

/// Builds a person with the few fields these dialogs read, everything else neutral.
OcptPerson _buildPerson({
  required String id,
  required String firstName,
  required String lastName,
}) => OcptPerson(
  id: id,
  firstName: firstName,
  lastName: lastName,
  email: "",
  phone: "",
  addressLine1: "",
  addressLine2: "",
  postalCode: "",
  city: "",
  region: "",
  country: "",
  colorIndex: 0,
  birthDate: null,
  minorNotes: "",
  maxDailyPresenceMinutes: null,
  isTransportAutonomous: null,
  accommodationNotes: "",
  travelNotes: "",
  dietaryNotes: "",
  allergies: "",
  measurementHeight: "",
  measurementChest: "",
  measurementWaist: "",
  measurementHips: "",
  sizeTop: "",
  sizeBottom: "",
  sizeShoes: "",
  hmcNotes: "",
  imageRightsStatus: OcptImageRightsStatus.notApplicable,
  imageRightsDate: null,
  imageRightsAssetId: null,
  photoAssetId: null,
  photo: null,
  imageRightsDocument: null,
  notes: "",
  commuteKmMilli: null,
  mileageRateId: null,
  positions: const [],
  skills: const [],
  unavailabilities: const [],
);

/// Two people with long names.
final phonePeople = [
  _buildPerson(id: 'p1', firstName: 'Marie-Christine', lastName: 'Delacroix-Beaumont'),
  _buildPerson(id: 'p2', firstName: 'Paul', lastName: 'Renaud'),
];
