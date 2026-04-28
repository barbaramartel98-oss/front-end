import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

void main() => runApp(const SpectroApp());

enum SpectrumMode { raw, calibrated, reflectance }
enum AppLang { en, es, fr }

class SpectroApp extends StatefulWidget {
  const SpectroApp({super.key});

  @override
  State<SpectroApp> createState() => _SpectroAppState();
}

class _SpectroAppState extends State<SpectroApp> {
  static const Color brand = Color(0xFFE53935);

  bool _darkMode = false;
  double _textScale = 1.0;
  AppLang _lang = AppLang.en;

  @override
  Widget build(BuildContext context) {
    final light = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF6F7FB),
      colorScheme:
          ColorScheme.fromSeed(seedColor: brand, brightness: Brightness.light),
      appBarTheme: const AppBarTheme(
        backgroundColor: brand,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
    );

    final dark = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF070A12),
      colorScheme:
          ColorScheme.fromSeed(seedColor: brand, brightness: Brightness.dark),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0D111B),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Compact Mobile Spectrometer',
      theme: _darkMode ? dark : light,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(_textScale),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: SpectroHome(
        brand: brand,
        darkMode: _darkMode,
        onToggleDarkMode: () => setState(() => _darkMode = !_darkMode),
        textScale: _textScale,
        onTextMinus: () => setState(
          () => _textScale = (_textScale - 0.05).clamp(0.85, 1.25),
        ),
        onTextPlus: () => setState(
          () => _textScale = (_textScale + 0.05).clamp(0.85, 1.25),
        ),
        lang: _lang,
        onLang: (v) => setState(() => _lang = v),
      ),
    );
  }
}

class SpectroHome extends StatefulWidget {
  final Color brand;
  final bool darkMode;
  final VoidCallback onToggleDarkMode;
  final double textScale;
  final VoidCallback onTextMinus;
  final VoidCallback onTextPlus;
  final AppLang lang;
  final ValueChanged<AppLang> onLang;

  const SpectroHome({
    super.key,
    required this.brand,
    required this.darkMode,
    required this.onToggleDarkMode,
    required this.textScale,
    required this.onTextMinus,
    required this.onTextPlus,
    required this.lang,
    required this.onLang,
  });

  @override
  State<SpectroHome> createState() => _SpectroHomeState();
}

class _SpectroHomeState extends State<SpectroHome>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  static const String backendBaseUrl = 'https://spectrometer-backend.onrender.com';

  final ImagePicker _picker = ImagePicker();
  XFile? _sampleImage;
  XFile? _darkImage;
  XFile? _referenceImage;

  SpectrumMode _mode = SpectrumMode.raw;
  bool _connected = false;
  bool _loading = false;
  bool _darkReferenceUsed = false;
  String _statusKey = 'status_idle';
  double _cursor = 0.55;

  String? _sessionId;
  Map<String, dynamic>? _results;
  Map<String, dynamic>? _chartRaw;
  Map<String, dynamic>? _chartCal;
  Map<String, dynamic>? _chartRef;
  List<dynamic> _flags = [];
  List<dynamic> _chartUrls = [];
  String? _selectedChartUrl;
  int _hoverIndex = -1;

  List<Map<String, dynamic>> _presets = [];
  String _selectedPreset = 'generic_spectral';

  Map<String, dynamic>? get _activeChart {
    switch (_mode) {
      case SpectrumMode.raw:
        return _chartRaw;
      case SpectrumMode.calibrated:
        return _chartCal;
      case SpectrumMode.reflectance:
        return _chartRef;
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      _setMode(SpectrumMode.values[_tabController.index]);
    });
    _loadPresets();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String t(String key) =>
      _strings[widget.lang]?[key] ?? _strings[AppLang.en]![key] ?? key;

  static const Map<AppLang, Map<String, String>> _strings = {
    AppLang.en: {
      'title': 'Compact Mobile Spectrometer',
      'raw': 'Raw',
      'cal': 'Calibrated',
      'ref': 'Reflectance',
      'raw_spec': 'Raw spectrum',
      'cal_spec': 'Calibrated spectrum',
      'ref_spec': 'Reflectance spectrum',
      'x_raw': 'Pixel position',
      'x_nm': 'Wavelength (nm)',
      'y_int': 'Intensity (a.u.)',
      'y_ref': 'Reflectance (R)',
      'acquire': 'Acquire',
      'save': 'Save',
      'export': 'Export',
      'connected': 'Connected',
      'not_connected': 'Not connected',
      'status_idle': 'Idle • Waiting for image analysis',
      'status_view': 'Viewing {mode}.',
      'status_acq': 'Acquired • Data received from backend',
      'status_save': 'Saved (demo)',
      'status_exp': 'Export links ready',
      'status_loading': 'Connecting to backend...',
      'status_backend_error': 'Backend connection failed',
      'note':
          'Acquire uploads an image to the Python backend and displays the returned analysis.',
      'cursor_px': 'Cursor: x={v} px',
      'cursor_nm': 'Cursor: λ={v} nm',
      'dark': 'Dark',
      'light': 'Light',
      'preset': 'Preset',
      'presets_loading': 'Loading presets...',
      'help': 'Help',
      'info': 'Info',
      'charts': 'Charts',
      'analysis_metrics': 'Analysis metrics',
      'flags': 'Flags',
      'session': 'Session',
      'upload_first': 'Please acquire an image first.',
      'help_text':
          '1. Choose a preset.\n2. Optionally upload a dark reference.\n3. Press Acquire.\n4. Pick a sample image.\n5. The app uploads it to the backend and shows the returned chart and metrics.',
      'info_empty': 'No preset information available.',
      'no_charts': 'No chart returned yet.',
      'graph_placeholder':
          'No graph yet.\nUpload an image to generate analysis.',
      'dark_ref': 'Dark Ref',
      'dark_ref_loaded': 'Dark reference loaded',
      'dark_ref_none': 'No dark reference',
      'dark_used': 'Dark calibration ON',
      'dark_not_used': 'Dark calibration OFF',
      'white_ref': 'White Ref',
      'white_ref_loaded': 'White reference loaded',
      'white_ref_none': 'No white reference',
    },
    AppLang.es: {
      'title': 'Espectrómetro móvil compacto',
      'raw': 'Bruto',
      'cal': 'Calibrado',
      'ref': 'Reflectancia',
      'raw_spec': 'Espectro bruto',
      'cal_spec': 'Espectro calibrado',
      'ref_spec': 'Espectro de reflectancia',
      'x_raw': 'Posición de píxel',
      'x_nm': 'Longitud de onda (nm)',
      'y_int': 'Intensidad (u.a.)',
      'y_ref': 'Reflectancia (R)',
      'acquire': 'Adquirir',
      'save': 'Guardar',
      'export': 'Exportar',
      'connected': 'Conectado',
      'not_connected': 'No conectado',
      'status_idle': 'En espera • Esperando análisis de imagen',
      'status_view': 'Mostrando {mode}.',
      'status_acq': 'Adquirido • Datos recibidos del backend',
      'status_save': 'Guardado (demo)',
      'status_exp': 'Enlaces de exportación listos',
      'status_loading': 'Conectando con el backend...',
      'status_backend_error': 'Error de conexión con el backend',
      'note':
          'Adquirir sube una imagen al backend en Python y muestra el análisis devuelto.',
      'cursor_px': 'Cursor: x={v} px',
      'cursor_nm': 'Cursor: λ={v} nm',
      'dark': 'Oscuro',
      'light': 'Claro',
      'preset': 'Preajuste',
      'presets_loading': 'Cargando preajustes...',
      'help': 'Ayuda',
      'info': 'Info',
      'charts': 'Gráficas',
      'analysis_metrics': 'Métricas del análisis',
      'flags': 'Indicadores',
      'session': 'Sesión',
      'upload_first': 'Primero debes analizar una imagen.',
      'help_text':
          '1. Elige un preajuste.\n2. Opcionalmente carga una referencia oscura.\n3. Pulsa Adquirir.\n4. Selecciona una imagen de muestra.\n5. La app la sube al backend y muestra la gráfica y las métricas.',
      'info_empty': 'No hay información del preajuste.',
      'no_charts': 'Todavía no se ha devuelto ninguna gráfica.',
      'graph_placeholder':
          'Todavía no hay gráfica.\nSube una imagen para generar el análisis.',
      'dark_ref': 'Ref. oscura',
      'dark_ref_loaded': 'Referencia oscura cargada',
      'dark_ref_none': 'Sin referencia oscura',
      'dark_used': 'Calibración oscura ACTIVADA',
      'dark_not_used': 'Calibración oscura DESACTIVADA',
      'white_ref': 'Ref. blanca',
      'white_ref_loaded': 'Referencia blanca cargada',
      'white_ref_none': 'Sin referencia blanca',
    },
    AppLang.fr: {
      'title': 'Spectromètre mobile compact',
      'raw': 'Brut',
      'cal': 'Étalonné',
      'ref': 'Réflectance',
      'raw_spec': 'Spectre brut',
      'cal_spec': 'Spectre étalonné',
      'ref_spec': 'Spectre de réflectance',
      'x_raw': 'Position pixel',
      'x_nm': 'Longueur d’onde (nm)',
      'y_int': 'Intensité (u.a.)',
      'y_ref': 'Réflectance (R)',
      'acquire': 'Acquérir',
      'save': 'Enregistrer',
      'export': 'Exporter',
      'connected': 'Connecté',
      'not_connected': 'Non connecté',
      'status_idle': 'Inactif • En attente d’analyse d’image',
      'status_view': 'Affichage {mode}.',
      'status_acq': 'Acquis • Données reçues du backend',
      'status_save': 'Enregistré (démo)',
      'status_exp': 'Liens d’export prêts',
      'status_loading': 'Connexion au backend...',
      'status_backend_error': 'Échec de connexion au backend',
      'note':
          'Acquérir envoie une image au backend Python et affiche l’analyse renvoyée.',
      'cursor_px': 'Curseur : x={v} px',
      'cursor_nm': 'Curseur : λ={v} nm',
      'dark': 'Sombre',
      'light': 'Clair',
      'preset': 'Préréglage',
      'presets_loading': 'Chargement des préréglages...',
      'help': 'Aide',
      'info': 'Info',
      'charts': 'Graphiques',
      'analysis_metrics': 'Mesures d’analyse',
      'flags': 'Indicateurs',
      'session': 'Session',
      'upload_first': 'Veuillez d’abord analyser une image.',
      'help_text':
          '1. Choisissez un préréglage.\n2. Chargez éventuellement une référence sombre.\n3. Appuyez sur Acquérir.\n4. Sélectionnez une image d’échantillon.\n5. L’application l’envoie au backend et affiche le graphique et les mesures.',
      'info_empty': 'Aucune information de préréglage disponible.',
      'no_charts': 'Aucun graphique renvoyé pour le moment.',
      'graph_placeholder':
          'Aucun graphique pour le moment.\nTéléversez une image pour générer l’analyse.',
      'dark_ref': 'Réf. sombre',
      'dark_ref_loaded': 'Référence sombre chargée',
      'dark_ref_none': 'Aucune référence sombre',
      'dark_used': 'Calibration sombre ACTIVÉE',
      'dark_not_used': 'Calibration sombre DÉSACTIVÉE',
      'white_ref': 'Réf. blanche',
      'white_ref_loaded': 'Référence blanche chargée',
      'white_ref_none': 'Aucune référence blanche',
    },
  };

  String _modeLabel(SpectrumMode m) {
    switch (m) {
      case SpectrumMode.raw:
        return t('raw');
      case SpectrumMode.calibrated:
        return t('cal');
      case SpectrumMode.reflectance:
        return t('ref');
    }
  }

  Future<void> _loadPresets() async {
    try {
      final response =
          await http.get(Uri.parse('$backendBaseUrl/presets')).timeout(
                const Duration(seconds: 10),
              );
      if (response.statusCode != 200) return;

      final decoded = jsonDecode(response.body);
      final presets = decoded['presets'];
      if (presets is! List) return;

      setState(() {
        _presets = presets
            .whereType<Map>()
            .map((e) => e.map((k, v) => MapEntry('$k', v)))
            .toList();
        if (_presets.isNotEmpty &&
            !_presets.any((p) => p['name'] == _selectedPreset)) {
          _selectedPreset = _presets.first['name'] ?? 'generic_spectral';
        }
      });
    } catch (_) {}
  }

  Future<void> _pickDarkImage() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.gallery,
    );

    if (image != null) {
      setState(() {
        _darkImage = image;
      });
    }
  }

  Future<void> _pickReferenceImage() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.gallery,
    );

    if (image != null) {
      setState(() {
        _referenceImage = image;
      });
    }
  }

  Future<void> _acquire() async {
    final XFile? picked =
        await _picker.pickImage(source: ImageSource.gallery);

    if (picked == null) return;

    _sampleImage = picked;

    setState(() {
      _loading = true;
      _statusKey = 'status_loading';
      _hoverIndex = -1;
    });

    try {
      final bytes = await picked.readAsBytes();

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$backendBaseUrl/analyse'),
      );

      request.fields['preset_name'] = _selectedPreset;

      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: picked.name,
        ),
      );

      if (_darkImage != null) {
        final darkBytes = await _darkImage!.readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes(
            'dark_file',
            darkBytes,
            filename: _darkImage!.name,
          ),
        );
      }

      if (_referenceImage != null) {
        final refBytes = await _referenceImage!.readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes(
            'reference_file',
            refBytes,
            filename: _referenceImage!.name,
          ),
        );
      }

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode != 200) {
        throw Exception('Backend error ${response.statusCode}');
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final results =
          (decoded['results'] as Map?)?.map((k, v) => MapEntry('$k', v)) ?? {};
      final flags = decoded['flags'] is List ? decoded['flags'] as List : [];
      final chartUrls =
          decoded['chart_urls'] is List ? decoded['chart_urls'] as List : [];

      setState(() {
        _connected = true;
        _loading = false;
        _statusKey = 'status_acq';
        _results = results;
        _flags = flags;
        _chartUrls = chartUrls;
        _selectedChartUrl =
            chartUrls.isNotEmpty ? '$backendBaseUrl${chartUrls.first}' : null;
        _sessionId = decoded['session_id']?.toString();
        _chartRaw = decoded['chart_data_raw'] as Map<String, dynamic>?;
        _chartCal = decoded['chart_data_calibrated'] as Map<String, dynamic>?;
        _chartRef = decoded['chart_data_reflectance'] as Map<String, dynamic>?;
        _darkReferenceUsed = decoded['dark_reference_used'] == true;
      });
    } catch (e) {
      setState(() {
        _connected = false;
        _loading = false;
        _statusKey = 'status_backend_error';
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not connect to backend: $e')),
      );
    }
  }

  void _setMode(SpectrumMode mode) {
    setState(() {
      _mode = mode;
      _statusKey = 'status_view';
    });
  }

  String _statusText() {
    final template = t(_statusKey);
    if (_statusKey == 'status_view') {
      return template.replaceAll('{mode}', _modeLabel(_mode));
    }
    return template;
  }

  String get _xLabel => _mode == SpectrumMode.raw ? t('x_raw') : t('x_nm');
  String get _yLabel =>
      _mode == SpectrumMode.reflectance ? t('y_ref') : t('y_int');

  String get _presetDescription {
    final match = _presets.cast<Map<String, dynamic>?>().firstWhere(
          (p) => p?['name'] == _selectedPreset,
          orElse: () => null,
        );
    return match?['description']?.toString() ?? t('info_empty');
  }

  List<MapEntry<String, String>> get _visibleMetrics {
    if (_results == null || _results!.isEmpty) {
      return [
        const MapEntry('Metric 1', '—'),
        const MapEntry('Metric 2', '—'),
        const MapEntry('Metric 3', '—'),
        const MapEntry('Metric 4', '—'),
      ];
    }

    final excluded = {'preset', 'interpretation', 'disclaimer'};
    final entries = _results!.entries
        .where((e) => !excluded.contains(e.key))
        .map((e) => MapEntry(_prettyLabel(e.key), '${e.value}'))
        .take(4)
        .toList();

    while (entries.length < 4) {
      entries.add(MapEntry('Metric ${entries.length + 1}', '—'));
    }

    return entries;
  }

  String _prettyLabel(String key) {
    return key
        .replaceAll('_', ' ')
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  void _save() {
    setState(() => _statusKey = 'status_save');
  }

  void _export() {
    if (_sessionId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('upload_first'))),
      );
      return;
    }

    setState(() => _statusKey = 'status_exp');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('export')),
        content: SelectableText(
          '$backendBaseUrl/export/$_sessionId/pdf\n\n$backendBaseUrl/export/$_sessionId/csv',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showInfoDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${t('info')} • $_selectedPreset'),
        content: SingleChildScrollView(
          child: Text(_presetDescription),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showHelpDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('help')),
        content: SingleChildScrollView(
          child: Text(t('help_text')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final cardBg = isDark ? const Color(0xFF0D111B) : Colors.white;
    final border = isDark ? const Color(0xFF1F2937) : const Color(0xFFE5E7EB);
    final plotBg = isDark ? const Color(0xFF060913) : const Color(0xFF111827);
    final bottomBar = isDark ? const Color(0xFF0D111B) : Colors.white;

    final activeChart = _activeChart;
    final hasInteractiveChart = activeChart != null &&
        (activeChart['series'] as List?)?.isNotEmpty == true;

    return Scaffold(
      appBar: AppBar(
        title: Text(t('title')),
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded),
          onPressed: _showHelpDialog,
        ),
        actions: [
          IconButton(
            tooltip: t('info'),
            onPressed: _showInfoDialog,
            icon: const Icon(Icons.info_outline_rounded),
          ),
          IconButton(
            tooltip: t('help'),
            onPressed: _showHelpDialog,
            icon: const Icon(Icons.help_outline_rounded),
          ),
          _LangDropdown(
            lang: widget.lang,
            onLang: widget.onLang,
            isDark: isDark,
          ),
          IconButton(
            tooltip: 'A-',
            onPressed: widget.onTextMinus,
            icon: const Text(
              'A−',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'A+',
            onPressed: widget.onTextPlus,
            icon: const Text(
              'A+',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: widget.darkMode ? t('light') : t('dark'),
            onPressed: widget.onToggleDarkMode,
            icon: Icon(
              widget.darkMode
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _StatusPill(
              connected: _connected,
              text: _connected ? t('connected') : t('not_connected'),
              isDark: isDark,
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Container(
            color: Theme.of(context).appBarTheme.backgroundColor,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(isDark ? 0.10 : 0.18),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withOpacity(0.25)),
              ),
              child: TabBar(
                controller: _tabController,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white.withOpacity(0.85),
                indicator: BoxDecoration(
                  color: Colors.white.withOpacity(isDark ? 0.14 : 0.22),
                  borderRadius: BorderRadius.circular(999),
                ),
                tabs: [
                  Tab(text: t('raw')),
                  Tab(text: t('cal')),
                  Tab(text: t('ref')),
                ],
                onTap: (i) => _setMode(SpectrumMode.values[i]),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: cardBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _mode == SpectrumMode.raw
                                    ? t('raw_spec')
                                    : _mode == SpectrumMode.calibrated
                                        ? t('cal_spec')
                                        : t('ref_spec'),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: t('acquire'),
                              icon: _loading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.bolt_rounded),
                              onPressed: _loading ? null : _acquire,
                            ),
                            IconButton(
                              tooltip: t('info'),
                              icon: const Icon(Icons.info_outline_rounded),
                              onPressed: _showInfoDialog,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Text(
                              '${t('preset')}: ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Expanded(
                              child: _presets.isEmpty
                                  ? Text(
                                      t('presets_loading'),
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.grey,
                                      ),
                                    )
                                  : Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        border: Border.all(color: border),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<String>(
                                          value: _selectedPreset,
                                          isExpanded: true,
                                          dropdownColor:
                                              isDark ? cardBg : Colors.white,
                                          items: _presets
                                              .map(
                                                (p) => DropdownMenuItem<String>(
                                                  value: p['name']?.toString(),
                                                  child: Text(
                                                    p['display_name']
                                                            ?.toString() ??
                                                        p['name'].toString(),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              )
                                              .toList(),
                                          onChanged: (value) {
                                            if (value == null) return;
                                            setState(() {
                                              _selectedPreset = value;
                                            });
                                          },
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _pickDarkImage,
                              icon: const Icon(Icons.nightlight_round),
                              label: Text(t('dark_ref')),
                            ),
                            OutlinedButton.icon(
                              onPressed: _pickReferenceImage,
                              icon: const Icon(Icons.wb_sunny_outlined),
                              label: Text(t('white_ref')),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _darkImage != null
                              ? t('dark_ref_loaded')
                              : t('dark_ref_none'),
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _referenceImage != null
                              ? t('white_ref_loaded')
                              : t('white_ref_none'),
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'x-axis: $_xLabel  •  y-axis: $_yLabel',
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          height: 220,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: plotBg,
                            border: Border.all(color: border),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: _loading
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : hasInteractiveChart
                                    ? LayoutBuilder(
                                        builder: (context, constraints) {
                                          return MouseRegion(
                                            onHover: (event) {
                                              final box = context
                                                  .findRenderObject() as RenderBox?;
                                              if (box == null) return;

                                              final local = box.globalToLocal(
                                                event.position,
                                              );
                                              final series =
                                                  (activeChart!['series'] as List);
                                              final firstSeries = series.first
                                                  as Map<String, dynamic>;
                                              final xVals =
                                                  (firstSeries['x'] as List)
                                                      .cast<num>();

                                              if (xVals.isEmpty) return;

                                              final tPos =
                                                  (local.dx /
                                                          constraints.maxWidth)
                                                      .clamp(0.0, 1.0);
                                              final idx =
                                                  (tPos * (xVals.length - 1))
                                                      .round();

                                              setState(() {
                                                _hoverIndex = idx;
                                              });
                                            },
                                            onExit: (_) {
                                              setState(() {
                                                _hoverIndex = -1;
                                              });
                                            },
                                            child: CustomPaint(
                                              painter: _InteractiveSpectrumPainter(
                                                chartData: activeChart,
                                                hoverIndex: _hoverIndex,
                                                dark: isDark,
                                              ),
                                              child: const SizedBox.expand(),
                                            ),
                                          );
                                        },
                                      )
                                    : _selectedChartUrl != null
                                        ? Image.network(
                                            _selectedChartUrl!,
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, __, ___) {
                                              return Center(
                                                child: Text(
                                                  t('no_charts'),
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    color: isDark
                                                        ? Colors.white70
                                                        : Colors.grey,
                                                  ),
                                                ),
                                              );
                                            },
                                          )
                                        : Center(
                                            child: Padding(
                                              padding: const EdgeInsets.all(20),
                                              child: Text(
                                                t('graph_placeholder'),
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: isDark
                                                      ? Colors.white70
                                                      : Colors.grey,
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Slider(
                          value: _cursor,
                          onChanged: (v) => setState(() => _cursor = v),
                        ),
                        Text(
                          _mode == SpectrumMode.raw
                              ? t('cursor_px').replaceAll(
                                  '{v}',
                                  (_cursor * 280).toStringAsFixed(0),
                                )
                              : t('cursor_nm').replaceAll(
                                  '{v}',
                                  (380 + _cursor * 400).toStringAsFixed(1),
                                ),
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.grey,
                          ),
                        ),
                        if (hasInteractiveChart && _hoverIndex >= 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: _HoverReadout(
                              chartData: activeChart,
                              hoverIndex: _hoverIndex,
                              dark: isDark,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  color: cardBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            t('analysis_metrics'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._visibleMetrics.asMap().entries.map((entry) {
                          final i = entry.key;
                          final item = entry.value;
                          return _MetricRow(
                            label: item.key,
                            value: item.value,
                            border: border,
                            last: i == _visibleMetrics.length - 1,
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  color: cardBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('flags'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (_flags.isEmpty)
                          Text(
                            '—',
                            style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.grey,
                            ),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _flags
                                .map(
                                  (f) => Chip(
                                    label: Text(f.toString()),
                                    side: BorderSide(color: border),
                                  ),
                                )
                                .toList(),
                          ),
                        const SizedBox(height: 14),
                        Text(
                          '${t('session')}: ${_sessionId ?? '—'}',
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _darkReferenceUsed
                              ? t('dark_used')
                              : t('dark_not_used'),
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.grey,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (_results?['interpretation'] != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _results!['interpretation'].toString(),
                            style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.grey[700],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (_chartUrls.length > 1) ...[
                  const SizedBox(height: 14),
                  Card(
                    color: cardBg,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('charts'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _chartUrls.map((url) {
                              final fullUrl = '$backendBaseUrl$url';
                              final selected = _selectedChartUrl == fullUrl;
                              return ChoiceChip(
                                label: Text(url.toString().split('/').last),
                                selected: selected,
                                onSelected: (_) {
                                  setState(() {
                                    _selectedChartUrl = fullUrl;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  _statusText(),
                  style: TextStyle(
                    color: isDark ? Colors.white70 : Colors.grey,
                  ),
                ),
                Text(
                  t('note'),
                  style: TextStyle(
                    color: isDark ? Colors.white54 : Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: border)),
              color: bottomBar,
            ),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _acquire,
                    icon: const Icon(Icons.bolt),
                    label: Text(t('acquire')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDarkImage,
                    icon: const Icon(Icons.nightlight_round),
                    label: Text(t('dark_ref')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save),
                    label: Text(t('save')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _export,
                    icon: const Icon(Icons.ios_share),
                    label: Text(t('export')),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  final String label;
  final String value;
  final Color border;
  final bool last;

  const _MetricRow({
    required this.label,
    required this.value,
    required this.border,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        if (!last) Divider(color: border, height: 18),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  final bool connected;
  final String text;
  final bool isDark;

  const _StatusPill({
    required this.connected,
    required this.text,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final bg = Colors.white.withOpacity(isDark ? 0.12 : 0.20);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withOpacity(isDark ? 0.18 : 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            connected ? Icons.link : Icons.link_off,
            size: 16,
            color: Colors.white,
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LangDropdown extends StatelessWidget {
  final AppLang lang;
  final ValueChanged<AppLang> onLang;
  final bool isDark;

  const _LangDropdown({
    required this.lang,
    required this.onLang,
    required this.isDark,
  });

  String code(AppLang l) {
    switch (l) {
      case AppLang.en:
        return 'EN';
      case AppLang.es:
        return 'ES';
      case AppLang.fr:
        return 'FR';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(isDark ? 0.10 : 0.18),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withOpacity(0.25)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<AppLang>(
          value: lang,
          dropdownColor: isDark ? const Color(0xFF0D111B) : Colors.white,
          iconEnabledColor: Colors.white,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
          items: AppLang.values
              .map(
                (l) => DropdownMenuItem<AppLang>(
                  value: l,
                  child: Text(code(l)),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) onLang(v);
          },
        ),
      ),
    );
  }
}

class _InteractiveSpectrumPainter extends CustomPainter {
  final Map<String, dynamic> chartData;
  final int hoverIndex;
  final bool dark;

  _InteractiveSpectrumPainter({
    required this.chartData,
    required this.hoverIndex,
    required this.dark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgGrid = Paint()
      ..color = Colors.white.withOpacity(dark ? 0.10 : 0.08)
      ..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final dy = size.height * i / 4;
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), bgGrid);
    }

    final seriesList = (chartData['series'] as List).cast<Map>().map((e) {
      return e.map((k, v) => MapEntry(k.toString(), v));
    }).toList();

    if (seriesList.isEmpty) return;

    double globalMinY = double.infinity;
    double globalMaxY = double.negativeInfinity;
    int maxLen = 0;

    for (final s in seriesList) {
      final y = (s['y'] as List).cast<num>().map((e) => e.toDouble()).toList();
      if (y.isEmpty) continue;
      globalMinY = math.min(globalMinY, y.reduce(math.min));
      globalMaxY = math.max(globalMaxY, y.reduce(math.max));
      maxLen = math.max(maxLen, y.length);
    }

    if (!globalMinY.isFinite || !globalMaxY.isFinite || maxLen < 2) return;

    final denomY =
        (globalMaxY - globalMinY).abs() < 1e-9 ? 1.0 : (globalMaxY - globalMinY);

    Offset mapPoint(int i, List<double> yVals) {
      final x = i / (yVals.length - 1) * size.width;
      final n = (yVals[i] - globalMinY) / denomY;
      final yPix = size.height * (0.90 - 0.80 * n);
      return Offset(x, yPix);
    }

    for (final s in seriesList) {
      final colorHex = (s['color'] ?? '#4FC3F7').toString();
      final color = _hexToColor(colorHex);
      final yVals =
          (s['y'] as List).cast<num>().map((e) => e.toDouble()).toList();

      if (yVals.length < 2) continue;

      final start = mapPoint(0, yVals);
      final path = Path()..moveTo(start.dx, start.dy);
      for (int i = 1; i < yVals.length; i++) {
        final p = mapPoint(i, yVals);
        path.lineTo(p.dx, p.dy);
      }

      final glow = Paint()
        ..color = color
        ..strokeWidth = 5
        ..style = PaintingStyle.stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

      final line = Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke;

      canvas.drawPath(path, glow);
      canvas.drawPath(path, line);
    }

    if (hoverIndex >= 0 && maxLen > 1) {
      final cx = hoverIndex / (maxLen - 1) * size.width;
      final cursorPaint = Paint()
        ..color = Colors.white.withOpacity(0.9)
        ..strokeWidth = 1.2;

      canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), cursorPaint);

      for (final s in seriesList) {
        final color = _hexToColor((s['color'] ?? '#4FC3F7').toString());
        final yVals =
            (s['y'] as List).cast<num>().map((e) => e.toDouble()).toList();

        if (hoverIndex >= yVals.length) continue;
        final p = mapPoint(hoverIndex, yVals);

        canvas.drawCircle(p, 4.5, Paint()..color = color);
        canvas.drawCircle(p, 2.3, Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _InteractiveSpectrumPainter oldDelegate) {
    return oldDelegate.hoverIndex != hoverIndex ||
        oldDelegate.chartData != chartData ||
        oldDelegate.dark != dark;
  }

  Color _hexToColor(String hex) {
    final cleaned = hex.replaceAll('#', '');
    final value = cleaned.length == 6 ? 'FF$cleaned' : cleaned;
    return Color(int.parse(value, radix: 16));
  }
}

class _HoverReadout extends StatelessWidget {
  final Map<String, dynamic> chartData;
  final int hoverIndex;
  final bool dark;

  const _HoverReadout({
    required this.chartData,
    required this.hoverIndex,
    required this.dark,
  });

  @override
  Widget build(BuildContext context) {
    final seriesList = (chartData['series'] as List).cast<Map>().map((e) {
      return e.map((k, v) => MapEntry(k.toString(), v));
    }).toList();

    if (seriesList.isEmpty) return const SizedBox.shrink();

    final first = seriesList.first;
    final xVals = (first['x'] as List).cast<num>();
    final xValue =
        hoverIndex < xVals.length ? xVals[hoverIndex].toDouble() : 0.0;

    return Wrap(
      spacing: 10,
      runSpacing: 6,
      children: [
        Text(
          'x: ${xValue.toStringAsFixed(1)}',
          style: TextStyle(
            color: dark ? Colors.white70 : Colors.grey[700],
            fontWeight: FontWeight.w700,
          ),
        ),
        ...seriesList.map((s) {
          final name = s['name'].toString();
          final color = Color(
            int.parse(
              'FF${s['color'].toString().replaceAll('#', '')}',
              radix: 16,
            ),
          );
          final yVals = (s['y'] as List).cast<num>();
          final yValue =
              hoverIndex < yVals.length ? yVals[hoverIndex].toDouble() : 0.0;

          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$name: ${yValue.toStringAsFixed(4)}',
                style: TextStyle(
                  color: dark ? Colors.white70 : Colors.grey[700],
                ),
              ),
            ],
          );
        }),
      ],
    );
  }
}