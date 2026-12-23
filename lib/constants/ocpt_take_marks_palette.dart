// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The gold a circled take is drawn with, as an ARGB integer: its ring in the log and the lit
/// button of the take.
///
/// A plain fixed colour, like `ocptScheduleEffectInteriorDayColor`: it must read the same in every
/// theme and in every legend, and green and red belong to the verdicts alone, amber to alerts.
const int ocptCircledGoldColor = 0xFFD4A22A;

/// The solid fill of a good take's verdict, as an ARGB integer: the lit "good" button and the
/// verdict mark of a list, which are one colour so the mark reads as the button's echo.
///
/// A plain fixed colour like [ocptCircledGoldColor], deep enough for white text in every theme.
const int ocptVerdictGoodFillColor = 0xFF2E7D52;

/// The solid fill of a partly good take's verdict, as an ARGB integer: a deep orange, apart from
/// the gold of a circled take, the amber of the alerts and the red of no good, and deep enough for
/// white text (more than 4.5:1) like the two others.
const int ocptVerdictPartialFillColor = 0xFFB35400;

/// The darker half of a partly good device's square, as an ARGB integer: the square is split in
/// two halves of [ocptVerdictPartialFillColor] and this one, a second cue beside the colour.
const int ocptVerdictPartialDeepColor = 0xFF5E2B00;

/// The solid fill of a no good take's verdict, as an ARGB integer: the lit "no good" button and
/// the verdict mark of a list. Fixed and deep like [ocptVerdictGoodFillColor].
const int ocptVerdictNoGoodFillColor = 0xFFB8393F;

/// The text colour on a solid verdict fill, as an ARGB integer: white in every theme.
const int ocptVerdictOnFillColor = 0xFFFFFFFF;

/// The lighter tint of the good verdict used for the label of an unlit button on a dark surface.
const int ocptVerdictGoodDarkTintColor = 0xFF7FD99E;

/// The lighter tint of the partly good verdict used for the label of an unlit button on a dark
/// surface.
const int ocptVerdictPartialDarkTintColor = 0xFFFFB470;

/// The lighter tint of the no good verdict used for the label of an unlit button on a dark
/// surface.
const int ocptVerdictNoGoodDarkTintColor = 0xFFFF8A8A;
