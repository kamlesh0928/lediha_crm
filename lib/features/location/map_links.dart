import 'package:url_launcher/url_launcher.dart';

/// Opens a position in the phone's maps app.
Future<void> openInMaps(num lat, num lng) async {
  await launchUrl(
    Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),
    mode: LaunchMode.externalApplication,
  );
}
