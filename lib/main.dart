import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:window_manager/window_manager.dart';

const String appTitle = 'MyPl@ntNet';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
       defaultTargetPlatform == TargetPlatform.linux ||
       defaultTargetPlatform == TargetPlatform.macOS)) {
    await windowManager.ensureInitialized();

    WindowOptions windowOptions = const WindowOptions(
      size: Size(440, 770),
      center: true,
      title: appTitle,
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(const PlantNetApp());
}
// void main() => runApp(const PlantNetApp());

class PlantNetApp extends StatelessWidget {
  const PlantNetApp({super.key});

  @override
  Widget build(BuildContext context) {
    const forest = Color(0xFF1F5D45);
    return MaterialApp(
      title: appTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: forest),
        scaffoldBackgroundColor: const Color(0xFFF5F7F2),
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      home: const IdentifyPage(),
    );
  }
}

class IdentifyPage extends StatefulWidget {
  const IdentifyPage({super.key});

  @override
  State<IdentifyPage> createState() => _IdentifyPageState();
}

class _IdentifyPageState extends State<IdentifyPage> {
  final _picker = ImagePicker();
  XFile? _image;
  Uint8List? _imageBytes;
  String _organ = 'auto';
  bool _isLoading = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];
  // String? _bestMatch;
  final Map<String, String> _kpniNames = {};
  bool _kpniReady = false;
  // int _kpniEntryCount = 0;
  String? _kpniError;

  @override
  void initState() {
    super.initState();
    _loadKpniNames();
  }

  Future<void> _loadKpniNames() async {
    try {
      final csv = await rootBundle.loadString('assets/KPNI.csv');
      final lines = const LineSplitter().convert(csv);
      for (var index = 1; index < lines.length; index++) {
        final fields = _parseCsvLine(lines[index]);
        if (fields.length < 2) continue;
        final keys = _taxonKeys(fields[0]);
        final koreanName = fields[1].trim();
        if (keys.isEmpty || koreanName.isEmpty) continue;
        _kpniNames.putIfAbsent(keys.first, () => koreanName);
        // _kpniEntryCount++;
      }
    } catch (error) {
      _kpniError = error.toString();
    } finally {
      if (mounted) setState(() => _kpniReady = true);
    }
  }

  List<String> _parseCsvLine(String line) {
    final fields = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    for (var index = 0; index < line.length; index++) {
      final character = line[index];
      if (character == '"') {
        if (inQuotes && index + 1 < line.length && line[index + 1] == '"') {
          field.write('"');
          index++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (character == ',' && !inQuotes) {
        fields.add(field.toString());
        field.clear();
      } else {
        field.write(character);
      }
    }
    fields.add(field.toString());
    return fields;
  }

  List<String> _taxonKeys(String scientificName) {
    final words = RegExp(r"'[^']*'|\S+")
        .allMatches(scientificName.trim())
        .map((match) => match.group(0)!)
        .toList();
    final taxon = <String>[];
    var index = 0;

    while (index < words.length && words[index] == '×') {
      index++;
    }
    if (index >= words.length) return const [];
    taxon.add(words[index++].replaceFirst(RegExp(r'^×'), '').toLowerCase());
    while (index < words.length && words[index] == '×') {
      index++;
    }
    if (index >= words.length) return const [];
    taxon.add(words[index++].toLowerCase());

    const ranks = {
      'subsp.', 'ssp.', 'var.', 'f.', 'forma', 'fo.', 'fma.',
      'nothosubsp.', 'nothovar.', 'nothof.',
    };
    while (index < words.length) {
      final word = words[index];
      if (ranks.contains(word.toLowerCase())) {
        if (index + 1 >= words.length) break;
        taxon.add(word.toLowerCase());
        taxon.add(words[index + 1].toLowerCase());
        index += 2;
      } else if ((word.startsWith("'") && word.endsWith("'"))) {
        taxon.add(word.toLowerCase());
        index++;
      } else {
        break;
      }
    }
    final fullKey = taxon.join(' ');
    final baseKey = taxon.take(2).join(' ');
    return fullKey == baseKey ? [baseKey] : [fullKey, baseKey];
  }

  String? _koreanName(Map<String, dynamic> result) {
    for (final key in _taxonKeys(_speciesName(result))) {
      final name = _kpniNames[key];
      if (name != null) return name;
    }
    return null;
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final image = await _picker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 2200,
      );
      if (image != null && mounted) {
        final bytes = await image.readAsBytes();
        setState(() {
          _image = image;
          _imageBytes = bytes;
          _error = null;
          _results = [];
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not open the image: $error');
    }
  }

  Future<void> _identify() async {
    final apiKey = '2b108Q0B8xYrLmojoWMphP0nS';
    if (_image == null) {
      setState(() => _error = 'Choose a plant photo first.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _results = [];
      // _bestMatch = null;
    });

    try {
      final uri = Uri.https(
        'my-api.plantnet.org',
        '/v2/identify/all',
        {'api-key': apiKey, 'lang': 'en', 'nb-results': '5'},
      );
      final imageBytes = await _image!.readAsBytes();
      final request = http.MultipartRequest('POST', uri)
        ..fields['organs'] = _organ
        ..files.add(http.MultipartFile.fromBytes(
          'images',
          imageBytes,
          filename: _image!.name,
        ));
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 60),
      );
      final response = await http.Response.fromStream(streamedResponse);
      final body = jsonDecode(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = body is Map ? body['message'] ?? body['error'] : null;
        throw Exception(detail?.toString() ?? 'Request failed (${response.statusCode}).');
      }
      if (body is! Map<String, dynamic>) {
        throw const FormatException('The API returned an unexpected response.');
      }

      final rawResults = body['results'];
      final results = rawResults is List
          ? rawResults.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      if (mounted) {
        setState(() {
          _results = results;
          // _bestMatch = body['bestMatch']?.toString();
          // _bestMatch = body['bestMatch']?.toString();
          if (results.isEmpty) _error = 'No plant matches were returned for this photo.';
        });
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        final message = error.toString().replaceFirst('Exception: ', '');
        setState(() => _error = 'Identification failed. $message');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _speciesName(Map<String, dynamic> result) {
    final species = result['species'];
    if (species is Map) {
      return (species['scientificName'] ?? species['scientificNameWithoutAuthor'] ?? 'Unknown species').toString();
    }
    return 'Unknown species';
  }

  TextSpan _speciesNameSpan(Map<String, dynamic> result) {
    const baseStyle = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
    final species = result['species'];
    if (species is! Map) {
      return const TextSpan(text: 'Unknown species', style: baseStyle);
    }

    final rawWithoutAuthor = species['scientificNameWithoutAuthor']?.toString().trim();
    final rawAuthor = species['author']?.toString().trim();
    final rawFull = species['scientificName']?.toString().trim();

    const ranks = {
      'subsp.', 'ssp.', 'var.', 'f.', 'forma', 'fo.', 'fma.',
      'nothosubsp.', 'nothovar.', 'nothof.', 'sect.', 'subsect.',
    };

    final spans = <TextSpan>[];

    if (rawWithoutAuthor != null && rawWithoutAuthor.isNotEmpty) {
      final tokens = rawWithoutAuthor.split(RegExp(r'\s+'));
      for (var i = 0; i < tokens.length; i++) {
        final token = tokens[i];
        final lower = token.toLowerCase();

        final isRank = ranks.contains(lower);
        final isHybrid = token == '×' || token == 'x';

        final fontStyle = (isRank || isHybrid) ? FontStyle.normal : FontStyle.italic;

        spans.add(TextSpan(
          text: i == 0 ? token : ' $token',
          style: baseStyle.copyWith(fontStyle: fontStyle),
        ));
      }

      if (rawAuthor != null && rawAuthor.isNotEmpty) {
        spans.add(TextSpan(
          text: ' $rawAuthor',
          style: baseStyle.copyWith(fontStyle: FontStyle.normal),
        ));
      } else if (rawFull != null && rawFull.startsWith(rawWithoutAuthor) && rawFull.length > rawWithoutAuthor.length) {
        final derivedAuthor = rawFull.substring(rawWithoutAuthor.length).trim();
        if (derivedAuthor.isNotEmpty) {
          spans.add(TextSpan(
            text: ' $derivedAuthor',
            style: baseStyle.copyWith(fontStyle: FontStyle.normal),
          ));
        }
      }
    } else if (rawFull != null && rawFull.isNotEmpty) {
      final tokens = rawFull.split(RegExp(r'\s+'));
      var isPastEpithet = false;

      for (var i = 0; i < tokens.length; i++) {
        final token = tokens[i];
        final lower = token.toLowerCase();

        final isRank = ranks.contains(lower);
        final isHybrid = token == '×' || token == 'x';

        FontStyle fontStyle;

        if (isRank || isHybrid) {
          fontStyle = FontStyle.normal;
          isPastEpithet = false;
        } else if (i == 0 || (i == 1 && tokens[0] == '×')) {
          fontStyle = FontStyle.italic;
        } else if (!isPastEpithet) {
          fontStyle = FontStyle.italic;
          isPastEpithet = true;
        } else {
          fontStyle = FontStyle.normal;
        }

        spans.add(TextSpan(
          text: i == 0 ? token : ' $token',
          style: baseStyle.copyWith(fontStyle: fontStyle),
        ));
      }
    } else {
      return const TextSpan(text: 'Unknown species', style: baseStyle);
    }

    return TextSpan(children: spans);
  }

  List<String> _commonNames(Map<String, dynamic> result) {
    final species = result['species'];
    final names = species is Map ? species['commonNames'] : null;
    if (names is List) {
      return names.map((e) => e.toString()).toList();
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final isWindows = defaultTargetPlatform == TargetPlatform.windows;
    return Scaffold(
      // appBar: AppBar(
      //   title: const Text('PlantNet'),
      //   centerTitle: false,
      //   backgroundColor: Colors.transparent,
      // ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            _photoCard(),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isLoading ? null : () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ),
                if (!isWindows) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isLoading ? null : () => _pickImage(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Camera'),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _organ,
              decoration: const InputDecoration(
                labelText: 'Photo shows',
                prefixIcon: Icon(Icons.spa_outlined),
              ),
              items: const [
                DropdownMenuItem(value: 'auto', child: Text('Auto')),
                DropdownMenuItem(value: 'leaf', child: Text('Leaf')),
                DropdownMenuItem(value: 'flower', child: Text('Flower')),
                DropdownMenuItem(value: 'fruit', child: Text('Fruit')),
                DropdownMenuItem(value: 'bark', child: Text('Bark')),
              ],
              onChanged: _isLoading ? null : (value) => setState(() => _organ = value ?? 'auto'),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _isLoading || !_kpniReady ? null : _identify,
              icon: _isLoading || !_kpniReady
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search),
              label: Text(
                !_kpniReady
                    ? 'Loading Korean names…'
                    : _isLoading
                        ? 'Identifying…'
                    : 'Identify',
                        // : 'Identify plant',
              ),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            ),
            // if (_kpniReady && _kpniError == null) ...[
            //   const SizedBox(height: 6),
            //   Text(
            //     'KPNI Korean names loaded: $_kpniEntryCount entries',
            //     textAlign: TextAlign.center,
            //     style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.55)),
            //   ),
            // ],
            if (_kpniError != null) ...[
              const SizedBox(height: 12),
              _errorCard('Could not load KPNI Korean names: $_kpniError'),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              _errorCard(_error!),
            ],
            if (_results.isNotEmpty) ...[
              const SizedBox(height: 28),
              const Text('Likely matches', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              // if (_bestMatch != null) ...[
              //   const SizedBox(height: 4),
              //   Text('Best match: $_bestMatch', style: TextStyle(color: Colors.black.withValues(alpha: 0.65))),
              // ],
              const SizedBox(height: 12),
              ..._results.asMap().entries.map((entry) => _resultCard(entry.key + 1, entry.value)),
            ],
            // const SizedBox(height: 24),
            // Text(
            //   'Identification powered by the Pl@ntNet recognition API. Results are suggestions and may be uncertain.',
            //   textAlign: TextAlign.center,
            //   style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.55)),
            // ),
          ],
        ),
      ),
    );
  }

  Widget _photoCard() {
    return ClipRRect(
      // borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 250,
        width: double.infinity,
        color: const Color(0xFFE4ECE4),
        child: _imageBytes == null
            ? const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.nature_outlined, size: 54, color: Color(0xFF557361)),
                  SizedBox(height: 8),
                  Text('Your plant photo will appear here'),
                ],
              )
            : Image.memory(
                _imageBytes!,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) =>
                    const Center(child: Icon(Icons.image_not_supported_outlined)),
              ),
      ),
    );
  }

  Widget _errorCard(String message) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFE9E5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(message, style: const TextStyle(color: Color(0xFF8E2D1C))),
      );

  Widget _resultCard(int rank, Map<String, dynamic> result) {
    final score = result['score'];
    final percentage = score is num ? '${(score * 100).toStringAsFixed(2)}%' : '—';
    final koreanName = _koreanName(result);
    final commonNames = _commonNames(result);
    if (koreanName != null) {
      commonNames.insert(0, koreanName);
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xFFE4ECE4),
              foregroundColor: const Color(0xFF1F5D45),
              child: Text('$rank'),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    _speciesNameSpan(result),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    commonNames.isEmpty ? '' : commonNames.join(' · '),
                    style: TextStyle(
                      color: commonNames.isEmpty ? Colors.black54 : const Color(0xFF1F5D45),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(percentage, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
