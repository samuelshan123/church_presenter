import 'dart:io';

/// Flutter runs this on each asset that `pubspec.yaml` lists it for, while it
/// builds the app, so the app gets the asset compressed and the project keeps
/// only the readable one.
void main(List<String> arguments) {
  String valueOf(String name) => arguments
      .firstWhere((argument) => argument.startsWith('--$name='))
      .substring(name.length + 3);

  final asset = File(valueOf('input')).readAsBytesSync();
  File(
    valueOf('output'),
  ).writeAsBytesSync(GZipCodec(level: ZLibOption.maxLevel).encode(asset));
}
