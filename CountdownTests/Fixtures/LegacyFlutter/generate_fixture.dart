import 'dart:convert';
import 'dart:io';

import 'package:hive/hive.dart';

enum CountdownTypeCache { trip, concert, party, birthday }

class CountdownCache {
  CountdownCache({
    required this.id,
    required this.title,
    required this.type,
    required this.startTime,
    this.imagePath,
  });

  final String id;
  final String title;
  final CountdownTypeCache type;
  final DateTime startTime;
  final String? imagePath;
}

class CountdownCacheAdapter extends TypeAdapter<CountdownCache> {
  @override
  int get typeId => 1;

  @override
  CountdownCache read(BinaryReader reader) {
    final fieldCount = reader.readByte();
    final fields = <int, dynamic>{
      for (var index = 0; index < fieldCount; index++)
        reader.readByte(): reader.read(),
    };
    return CountdownCache(
      id: fields[0] as String,
      title: fields[1] as String,
      type: fields[2] as CountdownTypeCache,
      startTime: DateTime.fromMillisecondsSinceEpoch(fields[3] as int),
      imagePath: fields[6] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, CountdownCache value) {
    writer
      ..writeByte(value.imagePath == null ? 4 : 5)
      ..writeByte(0)
      ..write(value.id)
      ..writeByte(1)
      ..write(value.title)
      ..writeByte(2)
      ..write(value.type)
      ..writeByte(3)
      ..write(value.startTime.millisecondsSinceEpoch);
    if (value.imagePath != null) {
      writer
        ..writeByte(6)
        ..write(value.imagePath);
    }
  }
}

class CountdownTypeCacheAdapter extends TypeAdapter<CountdownTypeCache> {
  @override
  int get typeId => 2;

  @override
  CountdownTypeCache read(BinaryReader reader) {
    return CountdownTypeCache.values[reader.readByte()];
  }

  @override
  void write(BinaryWriter writer, CountdownTypeCache value) {
    writer.writeByte(value.index);
  }
}

Future<void> main(List<String> arguments) async {
  final output = Directory(arguments.isEmpty ? '.' : arguments.single);
  final hiveFile = File('${output.path}/hive-countdown-storage.hive');
  if (hiveFile.existsSync()) {
    hiveFile.deleteSync();
  }
  Hive
    ..init(output.path)
    ..registerAdapter(CountdownCacheAdapter())
    ..registerAdapter(CountdownTypeCacheAdapter());

  final box = await Hive.openBox<CountdownCache>('hive-countdown-storage');
  await box.put(
    'fixture-trip',
    CountdownCache(
      id: 'fixture-trip',
      title: 'Old fixture title',
      type: CountdownTypeCache.trip,
      startTime: DateTime.utc(2035, 7, 1, 9, 30),
    ),
  );
  await box.put(
    'fixture-trip',
    CountdownCache(
      id: 'fixture-trip',
      title: 'Fixture holiday',
      type: CountdownTypeCache.trip,
      startTime: DateTime.utc(2035, 7, 1, 9, 30),
      imagePath: '/legacy/container/fixture-photo.jpg',
    ),
  );
  await box.put(
    'deleted-fixture',
    CountdownCache(
      id: 'deleted-fixture',
      title: 'Deleted fixture',
      type: CountdownTypeCache.birthday,
      startTime: DateTime.utc(2035, 8, 2),
    ),
  );
  await box.delete('deleted-fixture');
  await box.close();

  final localDate = DateTime(2035, 7, 1, 9, 30);
  final jsonFixture = [
    {
      'id': 'fixture-trip',
      'title': 'Fixture holiday',
      'type': 'trip',
      'startTime': localDate.toString(),
      'formattedTime': '09:30',
    },
  ];
  await File('${output.path}/legacy-countdowns.json').writeAsString(
    jsonEncode(jsonFixture),
  );
}
