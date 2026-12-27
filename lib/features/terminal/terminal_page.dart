import 'dart:convert';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../algo_interpreter/file_storage.dart';
import '../../algo_interpreter/syntax_highlighter.dart';
import '../../algo_interpreter/interpreter.dart';
import '../../algo_interpreter/debugger.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/ngenou_extension.dart';
import '../../core/providers/fichiers_provider.dart';
import '../../core/services/extensions_service.dart';
import '../../core/services/local_file_storage.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/widgets/algo_code_editor.dart';
import '../../core/widgets/app_bottom_sheet.dart';

class TerminalPage extends StatefulWidget {
  const TerminalPage({super.key});

  @override
  _TerminalPageState createState() => _TerminalPageState();
}

class _TerminalPageState extends State<TerminalPage> {
  final AlgoSyntaxController _controller = AlgoSyntaxController();
  final TextEditingController _outputController = TextEditingController();
  final GlobalKey<AlgoCodeEditorState> _editorKey =
      GlobalKey<AlgoCodeEditorState>();
  List<AlgoError> _errors = [];
  FileEvent? _lastFileEvent;
  bool _isRunning = false;
  bool _isInstallingExt = false;
  List<Map<String, dynamic>> _savedCodes = [];

  /// null = nouveau code non sauvegardé, sinon l'id en base.
  int? _currentProjectId;
  String? _currentProjectName;

  /// true si le code courant vient d'un exemple (pas encore sauvegardé sous un nom custom).
  bool _isExampleLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadSavedCodes();
  }

  Future<void> _loadSavedCodes() async {
    final codes = await DatabaseHelper.instance.getCodesSauvegardes();
    setState(() => _savedCodes = codes);
  }

  Future<void> _downloadAndInstallExtension(NgenouExtension? ext) async {
    if (ext == null) return;
    setState(() => _isInstallingExt = true);
    final service = context.read<ExtensionsService>();
    final success = await service.installExtension(ext);
    if (mounted) {
      setState(() => _isInstallingExt = false);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tRead('terminal_ui.ext_installed')),
            backgroundColor: const Color(0xFF2ECC71),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tRead('terminal_ui.ext_download_failed')),
            backgroundColor: const Color(0xFFE74C3C),
          ),
        );
      }
    }
  }

  final Map<String, String> exemples = {
    "Hello World": '''Algorithme HelloWorld
Debut
   Ecrire("Bonjour le monde !");
Fin''',
    "Factorielle": '''Algorithme Factorielle
Var
   n, i, resultat : Entier;
Debut
   Ecrire("Entrez un entier positif : ");
   Lire(n);
   resultat ← 1;
   Pour i ← 1 a n Faire
      resultat ← resultat * i;
   FinPour
   Ecrire("Factorielle de ", n, " = ", resultat);
Fin''',
    "Tri à bulles": '''Algorithme TriBulles
Var
   T : Tableau[1..5] de Entier;
   i, j, temp : Entier;
Debut
   T[1] ← 64;
   T[2] ← 25;
   T[3] ← 12;
   T[4] ← 22;
   T[5] ← 11;
   Pour i ← 1 a 4 Faire
      Pour j ← 1 a 5-i Faire
         Si (T[j] > T[j+1]) Alors
            temp ← T[j];
            T[j] ← T[j+1];
            T[j+1] ← temp;
         FinSi
      FinPour
   FinPour
   Pour i ← 1 a 5 Faire
      Ecrire(T[i]);
   FinPour
Fin''',
    "Recherche dichotomique": '''Algorithme RechercheDicho
Var
   T : Tableau[1..7] de Entier;
   cible, gauche, droite, milieu : Entier;
   trouve : Booléen;
Debut
   T[1] ← 1; T[2] ← 3; T[3] ← 5; T[4] ← 7; T[5] ← 9; T[6] ← 11; T[7] ← 13;
   Ecrire("Valeur à chercher : ");
   Lire(cible);
   gauche ← 1;
   droite ← 7;
   trouve ← Faux;
   Tant que (gauche ≤ droite ET NON trouve) Faire
      milieu ← (gauche + droite) DIV 2;
      Si (T[milieu] = cible) Alors
         trouve ← Vrai;
      Sinon
         Si (T[milieu] < cible) Alors
            gauche ← milieu + 1;
         Sinon
            droite ← milieu - 1;
         FinSi
      FinSi
   FinTantQue
   Si (trouve) Alors
      Ecrire("Trouvé à l'indice ", milieu);
   Sinon
      Ecrire("Non trouvé");
   FinSi
Fin''',
    "Fonction (Carré & Somme)": '''Algorithme ExempleFonction
Fonction Carre(Entrée x : Entier) : Entier
Début
   Retourner(x * x);
FinFonction

Var
   n, res : Entier;
Début
   n ← 5;
   res ← Carre(n) + 1;
   Ecrire("Carre(", n, ") + 1 = ", res);
Fin''',
    "Procédure (Échange)": '''Algorithme ExempleProcedure
Procédure Echanger(Entrée/Sortie a : Entier, Entrée/Sortie b : Entier)
Variables
   tmp : Entier;
Début
   tmp ← a;
   a ← b;
   b ← tmp;
FinProcédure

Var
   x, y : Entier;
Début
   x ← 10;
   y ← 25;
   Echanger(x, y);
   Ecrire("x = ", x, ", y = ", y);
Fin''',
    "Fichiers (Clients)": '''Algorithme ExempleFichier
Type Structure Client
   Nom : Chaîne * 25;
   Prenom : Chaîne * 25;
FinStruct

Var
   clt : Client;
Début
   Ouvrir "clients.txt" en 1 en Ecriture;
   clt.Nom ← "Dupont";
   clt.Prenom ← "Jean";
   EcrireFichier 1, clt;
   Fermer(1);

   Ouvrir "clients.txt" en 1 en Lecture;
   TantQue Non EOF(1) Faire
      LireFichier 1, clt;
      Ecrire("Client : ", clt.Nom, " ", clt.Prenom);
   FinTantQue
   Fermer(1);
Fin''',
  };

  String _exampleDisplayLabel(BuildContext context, String key) {
    return switch (key) {
      'Hello World' => context.t('terminal_ui.ex_hello'),
      'Factorielle' => context.t('terminal_ui.ex_factorial'),
      'Tri à bulles' => context.t('terminal_ui.ex_bubble'),
      'Recherche dichotomique' => context.t('terminal_ui.ex_binary'),
      'Fonction (Carré & Somme)' => context.t('terminal_ui.ex_function'),
      'Procédure (Échange)' => context.t('terminal_ui.ex_procedure'),
      'Fichiers (Clients)' => context.t('terminal_ui.ex_files'),
      _ => key,
    };
  }

  void _loadCodeString(
    String codeText, {
    int? projectId,
    String? projectName,
    bool isExample = false,
  }) {
    setState(() {
      _controller.text = codeText;
      _outputController.text = "";
      _errors = [];
      _lastFileEvent = null;
      _currentProjectId = projectId;
      _currentProjectName = projectName;
      _isExampleLoaded = isExample;
    });
  }

  void _runCode() async {
    final fichiersProvider = context.read<FichiersProvider>();
    fichiersProvider.updateLiveEvent(null);
    setState(() {
      _isRunning = true;
      _outputController.text = "";
      _errors = [];
      _lastFileEvent = null;
    });

    await Interpreter.runCode(
      _controller.text,
      (out) {
        setState(() => _outputController.text += "$out\n");
      },
      (promptMsg) async {
        String prompt = promptMsg ?? AppL10n.tr("terminal_ui.input_expected");
        String type = "texte";
        if (promptMsg != null && promptMsg.contains('|')) {
          final parts = promptMsg.split('|');
          prompt = parts[0];
          type = parts[1].toLowerCase();
        }

        String result = "";
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            final tCtrl = TextEditingController();
            String? errorText;
            return StatefulBuilder(
              builder: (context, setDialogState) {
                bool validerSaisie() {
                  final val = tCtrl.text.trim();
                  if (val.isEmpty) {
                    setDialogState(
                      () => errorText = context.tRead('terminal_ui.input_empty'),
                    );
                    return false;
                  }
                  if (type == 'entier') {
                    if (int.tryParse(val) == null) {
                      setDialogState(
                        () => errorText = context.tRead('terminal_ui.input_invalid_int'),
                      );
                      return false;
                    }
                  } else if (type == 'réel' || type == 'reel') {
                    if (double.tryParse(val) == null) {
                      setDialogState(
                        () =>
                            errorText = context.tRead('terminal_ui.input_invalid_real'),
                      );
                      return false;
                    }
                  } else if (type == 'booléen' || type == 'booleen') {
                    final lower = val.toLowerCase();
                    if (lower != 'vrai' &&
                        lower != 'faux' &&
                        lower != 'true' &&
                        lower != 'false') {
                      setDialogState(
                        () => errorText = context.tRead('terminal_ui.input_invalid_bool'),
                      );
                      return false;
                    }
                  }
                  result = val;
                  return true;
                }

                return AlertDialog(
                  title: Text(prompt),
                  content: TextField(
                    controller: tCtrl,
                    autofocus: true,
                    keyboardType:
                        (type == 'entier' || type == 'réel' || type == 'reel')
                        ? const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          )
                        : TextInputType.text,
                    decoration: InputDecoration(
                      errorText: errorText,
                      hintText: context.t('terminal_ui.input_hint'),
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) {
                      if (validerSaisie()) {
                        Navigator.pop(context);
                      }
                    },
                  ),
                  actions: [
                    TextButton(
                      onPressed: () {
                        if (validerSaisie()) {
                          Navigator.pop(context);
                        }
                      },
                      child: Text(context.t('terminal_ui.validate')),
                    ),
                  ],
                );
              },
            );
          },
        );
        return result.isEmpty ? "0" : result;
      },
      (errs) {
        setState(() => _errors = errs);
      },
      fileStorage: LocalFileStorage(),
      onFileEvent: (ev) {
        fichiersProvider.updateLiveEvent(ev);
        if (mounted) {
          setState(() => _lastFileEvent = ev);
        }
      },
    );

    if (mounted) {
      fichiersProvider.loadFiles();
    }

    if (_controller.text.trim().isNotEmpty) {
      DatabaseHelper.instance.insertHistoriqueTerminal(
        _controller.text,
        _outputController.text,
      );
    }

    setState(() {
      _isRunning = false;
    });
  }

  void _showScriptsModal() {
    showAppModalBottomSheet<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return AppBottomSheet(
              title: context.t('terminal_ui.scripts_title'),
              heightFactor: 0.72,
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                              context.t('terminal_ui.examples_section'),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                          ...exemples.keys.map(
                            (k) => ListTile(
                              leading: const Icon(Icons.code),
                              title: Text(_exampleDisplayLabel(context, k)),
                              onTap: () {
                                Navigator.pop(context);
                                _loadCodeString(exemples[k]!, isExample: true);
                              },
                            ),
                          ),
                          if (_savedCodes.isNotEmpty) ...[
                            const Divider(),
                            Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Text(
                                context.t('terminal_ui.saved_section'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                            ..._savedCodes.map(
                              (s) => ListTile(
                                leading: const Icon(Icons.save),
                                title: Text(s['nom'] as String),
                                trailing: IconButton(
                                  icon: const Icon(
                                    Icons.delete,
                                    color: Colors.red,
                                  ),
                                  onPressed: () async {
                                    bool? confirm = await showDialog<bool>(
                                      context: context,
                                      builder: (c) => AlertDialog(
                                        title: Text(c.t('terminal_ui.delete_script_title')),
                                        content: Text(
                                          c.t('terminal_ui.delete_script_body', {'name': '${s['nom']}'}),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(c, false),
                                            child: Text(c.t('common.cancel')),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(c, true),
                                            child: Text(
                                              c.t('common.delete'),
                                              style: const TextStyle(
                                                color: Colors.red,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirm == true) {
                                      await DatabaseHelper.instance
                                          .deleteCodeSauvegarde(s['id'] as int);
                                      await _loadSavedCodes();
                                      setModalState(
                                        () {},
                                      ); // update the bottom sheet
                                      if (mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              context.tRead('terminal_ui.script_deleted', {'name': '${s['nom']}'}),
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                                ),
                                onTap: () {
                                  Navigator.pop(context);
                                  _loadCodeString(
                                    s['code'] as String,
                                    projectId: s['id'] as int,
                                    projectName: s['nom'] as String,
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                );
              },
            );
          }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    final extService = context.watch<ExtensionsService>();
    final isExtInstalled = extService.isInstalled('algo_interpreter');

    if (!isExtInstalled) {
      final ext = extService.getExtensionById('algo_interpreter');
      return Scaffold(
        appBar: AppBar(title: Text(context.t('terminal_ui.terminal_title'))),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.08),
                  ),
                ),
                color: context.colors.cardSurface,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF2ECC71,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: const Color(
                              0xFF2ECC71,
                            ).withValues(alpha: 0.35),
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.terminal_rounded,
                          color: Color(0xFF2ECC71),
                          size: 38,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        context.t('terminal_ui.ext_required_title'),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.t('terminal_ui.ext_required_body'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.75)
                              : Colors.black.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : const Color(0xFFF6F7F9),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.06)
                                : Colors.black.withValues(alpha: 0.05),
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.folder_zip_rounded,
                                      size: 18,
                                      color: Color(0xFF2ECC71),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      context.t('terminal_ui.size_label'),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF2ECC71,
                                    ).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    ext?.taille ?? "48 Ko",
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF2ECC71),
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.person_outline_rounded,
                                      size: 18,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black45,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      context.t('terminal_ui.author_label'),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  ext?.auteur ?? "Yamga Daniel",
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: _isInstallingExt
                              ? null
                              : () => _downloadAndInstallExtension(ext),
                          icon: _isInstallingExt
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.download_rounded),
                          label: Text(
                            _isInstallingExt
                                ? context.t('terminal_ui.downloading')
                                : context.t('terminal_ui.download_interpreter', {'size': ext?.taille ?? '48 Ko'}),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2ECC71),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(context.t('terminal_ui.back_to_course')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final bool isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final double screenWidth = MediaQuery.of(context).size.width;
    final bool isWideDesktop = screenWidth >= 960;
    final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;
    final int editorFlex = isKeyboardOpen ? 1 : (isTablet ? 6 : 5);
    final int outputFlex = isTablet ? 2 : 3;
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.terminal_rounded, size: 18, color: accent),
            ),
            const SizedBox(width: 10),
            Text(
              context.t('terminal_ui.terminal_title'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        actions: [
          if (screenWidth >= 600) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.folder_copy_rounded, size: 17),
                label: Text(context.t('terminal_ui.files_btn')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(color: accent.withValues(alpha: 0.4)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => context.push('/fichiers'),
              ),
            ),
            const SizedBox(width: 6),
          ] else
            IconButton(
              icon: const Icon(Icons.folder_copy_rounded),
              tooltip: context.t('terminal_ui.files_manager_tooltip'),
              onPressed: () => context.push('/fichiers'),
            ),
          IconButton(
            icon: const Icon(Icons.library_books_rounded),
            tooltip: context.t('terminal_ui.scripts_title'),
            onPressed: _showScriptsModal,
          ),
          IconButton(
            icon: const Icon(Icons.save_rounded),
            tooltip: context.t('terminal_ui.save_shortcut_tooltip'),
            onPressed: _saveWithCtrlS,
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(isWideDesktop ? 16.0 : 12.0),
          child: isWideDesktop && !isKeyboardOpen
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 6,
                      child: _buildEditorPanel(isDark, accent, isDesktop: true),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 4,
                      child: Column(
                        children: [
                          if (_lastFileEvent != null)
                            _buildLiveFileBandeau(isDark),
                          Expanded(child: _buildOutputPanel(isDark, accent)),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    Expanded(
                      flex: editorFlex,
                      child: _buildEditorPanel(
                        isDark,
                        accent,
                        isDesktop: false,
                      ),
                    ),
                    _buildActionBar(isDark, accent, isDesktop: false),
                    if (!isKeyboardOpen) ...[
                      if (_lastFileEvent != null) _buildLiveFileBandeau(isDark),
                      Expanded(
                        flex: outputFlex,
                        child: _buildOutputPanel(isDark, accent),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _showSaveScriptDialog() async {
    if (_controller.text.trim().isEmpty) return;
    String nom = "";
    await showDialog(
      context: context,
      builder: (context) {
        final tCtrl = TextEditingController();
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(context.t('terminal_ui.save_dialog_title')),
          content: TextField(
            controller: tCtrl,
            autofocus: true,
            decoration: InputDecoration(hintText: context.t('terminal_ui.script_name_hint')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.t('common.cancel')),
            ),
            FilledButton(
              onPressed: () {
                nom = tCtrl.text;
                Navigator.pop(context);
              },
              child: Text(context.t('common.save')),
            ),
          ],
        );
      },
    );
    if (nom.trim().isNotEmpty) {
      final id = await DatabaseHelper.instance.insertCodeSauvegarde(
        nom.trim(),
        _controller.text,
      );
      setState(() {
        _currentProjectId = id;
        _currentProjectName = nom.trim();
        _isExampleLoaded = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            content: Text(context.tRead('terminal_ui.script_saved', {'name': nom.trim()})),
          ),
        );
      }
      _loadSavedCodes();
    }
  }

  /// Ctrl+S : comportement intelligent selon l'état du code courant.
  Future<void> _saveWithCtrlS() async {
    if (_controller.text.trim().isEmpty) return;

    // Cas 1 : projet déjà sauvegardé → mise à jour silencieuse
    if (_currentProjectId != null && !_isExampleLoaded) {
      await DatabaseHelper.instance.updateCodeSauvegarde(
        _currentProjectId!,
        _controller.text,
      );
      await _loadSavedCodes();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 2),
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF2ECC71),
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  context.tRead('terminal_ui.save_silent_success'),
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        );
      }
      return;
    }

    // Cas 2 : nouveau code non sauvegardé ou exemple → demander un nom
    await _showSaveScriptDialog();
  }

  Widget _buildEditorPanel(
    bool isDark,
    Color accent, {
    required bool isDesktop,
  }) {
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : Colors.black.withValues(alpha: 0.08);
    final lineCount = _controller.text.isEmpty
        ? 1
        : '\n'.allMatches(_controller.text).length + 1;

    return Container(
      decoration: BoxDecoration(
        color: context.colors.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : Colors.black.withValues(alpha: 0.025),
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                Icon(Icons.code_rounded, size: 17, color: accent),

                const SizedBox(width: 8),
                if (_currentProjectName != null) ...[
                  Text(
                    _currentProjectName!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _controller,
                  builder: (_, val, __) {
                    final lines = val.text.isEmpty
                        ? lineCount
                        : '\n'.allMatches(val.text).length + 1;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        context.t(lines > 1 ? 'terminal_ui.lines_many' : 'terminal_ui.lines_one', {'count': '$lines'}),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    );
                  },
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _controller.clear();
                      _outputController.clear();
                      _errors = [];
                      _lastFileEvent = null;
                      _currentProjectId = null;
                      _currentProjectName = null;
                      _isExampleLoaded = false;
                    });
                  },
                  icon: Icon(
                    Icons.delete_sweep_rounded,
                    size: 16,
                    color: isDark
                        ? context.colors.textSecondary
                        : context.colors.textSecondary,
                  ),
                  label: Text(
                    context.t('terminal_ui.clear'),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? context.colors.textSecondary
                          : context.colors.textSecondary,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(6.0),
              child: AlgoCodeEditor(
                key: _editorKey,
                controller: _controller,
                hintText: context.t('terminal_ui.editor_hint'),
                onRun: _isRunning ? null : _runCode,
                onSave: _saveWithCtrlS,
              ),
            ),
          ),
          if (isDesktop)
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: borderColor)),
                color: isDark
                    ? Colors.white.withValues(alpha: 0.02)
                    : Colors.black.withValues(alpha: 0.02),
              ),
              child: _buildActionBar(isDark, accent, isDesktop: true),
            ),
        ],
      ),
    );
  }

  Widget _buildActionBar(bool isDark, Color accent, {required bool isDesktop}) {
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: 10.0,
        horizontal: isDesktop ? 12.0 : 0.0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (isDesktop) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.keyboard_rounded,
                    size: 14,
                    color: isDark
                        ? context.colors.textSecondary
                        : context.colors.textSecondary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    context.t('terminal_ui.run_shortcut'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? context.colors.textSecondary
                          : context.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
          ],
          FilledButton.icon(
            icon: _isRunning
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.2,
                    ),
                  )
                : const Icon(Icons.play_arrow_rounded, size: 20),
            label: Text(
              _isRunning ? context.t('terminal_ui.running') : context.t('terminal_ui.run'),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              minimumSize: const Size(136, 40),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _isRunning ? null : _runCode,
          ),
        ],
      ),
    );
  }

  Widget _buildOutputPanel(bool isDark, Color accent) {
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : Colors.black.withValues(alpha: 0.08);
    final hasErrors = _errors.isNotEmpty;
    final statusColor = _isRunning
        ? accent
        : (hasErrors ? context.colors.error : context.colors.success);
    final statusLabel = _isRunning
        ? context.t('terminal_ui.status_running')
        : (hasErrors
              ? context.t(_errors.length > 1 ? 'terminal_ui.errors_many' : 'terminal_ui.errors_one', {'count': '${_errors.length}'})
              : context.t('terminal_ui.status_ready'));

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.colors.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasErrors
              ? context.colors.error.withValues(alpha: 0.45)
              : borderColor,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : Colors.black.withValues(alpha: 0.025),
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.terminal_rounded,
                  size: 17,
                  color: hasErrors ? context.colors.error : context.colors.success,
                ),
                const SizedBox(width: 8),
                Text(
                  context.t('terminal_ui.output_title'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    Icons.clear_all_rounded,
                    size: 18,
                    color: isDark
                        ? context.colors.textSecondary
                        : context.colors.textSecondary,
                  ),
                  tooltip: context.t('terminal_ui.clear_console_tooltip'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() {
                      _outputController.clear();
                      _errors = [];
                    });
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              color: context.colors.background,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _outputController,
                        builder: (context, value, child) {
                          final isEmpty = value.text.isEmpty && _errors.isEmpty;
                          final textToShow = isEmpty
                              ? context.t('terminal_ui.output_empty_hint')
                              : "${value.text}${_errors.isNotEmpty ? '\n${context.t('terminal_ui.errors_header')}\n${_errors.map((e) => e.toString()).join('\n')}' : ''}";

                          return SelectableText(
                            textToShow,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: isEmpty
                                  ? (isDark ? Colors.white38 : Colors.black38)
                                  : (_errors.isNotEmpty
                                        ? (isDark
                                              ? Colors.red[300]
                                              : Colors.red[800])
                                        : (isDark
                                              ? Colors.white
                                              : Colors.black87)),
                              fontFamily: 'monospace',
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  if (_errors.any((e) => e.line > 0))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _errors
                            .where((e) => e.line > 0)
                            .map(
                              (e) => ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: Icon(
                                  Icons.my_location_rounded,
                                  size: 14,
                                  color: isDark
                                      ? Colors.red[200]
                                      : Colors.red[800],
                                ),
                                label: Text(
                                  context.t('terminal_ui.go_to_line', {'line': '${e.line}'}),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.red[200]
                                        : Colors.red[800],
                                  ),
                                ),
                                backgroundColor: context.colors.error.withValues(
                                  alpha: 0.14,
                                ),
                                side: BorderSide(
                                  color: context.colors.error.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                                onPressed: () =>
                                    _editorKey.currentState?.jumpToLine(e.line),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _modeLabel(FileOpenMode mode) {
    switch (mode) {
      case FileOpenMode.lecture:
        return AppL10n.tr('terminal_ui.mode_read');
      case FileOpenMode.ecriture:
        return AppL10n.tr('terminal_ui.mode_write');
      case FileOpenMode.ajout:
        return AppL10n.tr('terminal_ui.mode_append');
    }
  }

  Widget _buildLiveFileBandeau(bool isDark) {
    final ev = _lastFileEvent!;
    final accent = Theme.of(context).primaryColor;
    final isClosed = ev.type == FileEventType.close;
    final hasRecordHighlight =
        ev.record != null &&
        (ev.type == FileEventType.read || ev.type == FileEventType.write);
    final recordText = hasRecordHighlight
        ? (ev.record is Map ? jsonEncode(ev.record) : '${ev.record}')
        : null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.colors.cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isClosed
              ? (isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.black.withValues(alpha: 0.1))
              : accent.withValues(alpha: 0.55),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(
            isClosed ? Icons.lock_outline_rounded : Icons.sync_alt_rounded,
            size: 16,
            color: isClosed ? Colors.grey : accent,
          ),
          Text(
            context.t('terminal_ui.channel_label', {'channel': '${ev.channel}', 'file': ev.fileName}),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: (isClosed ? Colors.grey : accent).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              isClosed ? context.t('terminal_ui.closed') : _modeLabel(ev.mode),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isClosed ? Colors.grey : accent,
              ),
            ),
          ),
          Text(
            context.t('terminal_ui.line_pos', {'pos': '${ev.linePosition}', 'total': '${ev.totalLines}'}),
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
          ),
          if (ev.isEof)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: context.colors.warning.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'EOF',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.orange,
                ),
              ),
            ),
          if (recordText != null)
            InkWell(
              onTap: () => context.push('/fichiers'),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.colors.success.withValues(
                    alpha: isDark ? 0.22 : 0.16,
                  ),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: context.colors.success.withValues(alpha: 0.65),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      ev.type == FileEventType.write
                          ? Icons.edit_note_rounded
                          : Icons.visibility_rounded,
                      size: 14,
                      color: context.colors.success,
                    ),
                    const SizedBox(width: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Text(
                        context.t(
                          ev.type == FileEventType.write
                              ? 'terminal_ui.record_written'
                              : 'terminal_ui.record_read',
                          {'data': recordText},
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
