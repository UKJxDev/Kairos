import 'package:flutter/material.dart';

/// The colours a named list can have; [AgendaList.colorIndex] picks one.
/// Deep enough to read as text and icons on the light page.
const agendaListColors = [
  Color(0xFFE03131),
  Color(0xFFF08C00),
  Color(0xFFD9A400),
  Color(0xFF2F9E44),
  Color(0xFF1C7ED6),
  Color(0xFF9C36B5),
  Color(0xFFD6336C),
  Color(0xFF8D6E63),
];

/// The colour for [colorIndex], wrapping round for an unknown index.
Color agendaListColor(int colorIndex) =>
    agendaListColors[colorIndex % agendaListColors.length];
