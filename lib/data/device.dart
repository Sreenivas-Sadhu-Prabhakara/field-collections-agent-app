import 'dart:async';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/geo.dart';

/// A location attempt: a fix, or the plain reason there is none.
class LocateResult {
  const LocateResult.fix(GeoFix this.fix) : problem = null;
  const LocateResult.failed(String this.problem) : fix = null;
  final GeoFix? fix;
  final String? problem;
}

/// What the app needs from the phone: GPS and the share sheet.
abstract class Device {
  Future<LocateResult> locate();

  /// Opens the phone's share sheet. True only if the platform reports the
  /// share went through; even then the app cannot know it was delivered.
  Future<bool> share(String text, {String subject = ''});

  Future<void> copy(String text) => Clipboard.setData(ClipboardData(text: text));
}

class RealDevice extends Device {
  @override
  Future<LocateResult> locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocateResult.failed('Location is switched off on this phone.');
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        return const LocateResult.failed('Location permission was refused.');
      }
      // A fresh fix only, never getLastKnownPosition: a cached position from
      // the last stop would put this receipt at the wrong door.
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 25)),
      );
      return LocateResult.fix(GeoFix(
        lat: p.latitude,
        lng: p.longitude,
        at: p.timestamp.toUtc(),
        accuracyM: p.accuracy > 0 ? p.accuracy : null,
        mocked: p.isMocked,
      ));
    } on TimeoutException {
      return const LocateResult.failed('No GPS fix within 25 seconds.');
    } on Exception catch (e) {
      return LocateResult.failed('Could not get a location ($e).');
    }
  }

  @override
  Future<bool> share(String text, {String subject = ''}) async {
    try {
      final r = await SharePlus.instance.share(ShareParams(text: text, subject: subject));
      return r.status == ShareResultStatus.success;
    } on Exception {
      return false;
    }
  }
}
