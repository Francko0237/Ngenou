import 'package:material_ui/material_ui.dart';
import '../../core/models/matiere.dart';
import '../../core/models/notion.dart';
import '../../core/models/lecon.dart';
import '../../core/models/exercice.dart';

/// English translation of the built-in Microcomputer / Computer Fundamentals course.
/// Preserves exact same IDs (`micro_ordi`, `mo_n*`, `mo_l*`, `mo_ex*`).
class MicroOrdiModuleDataEn {
  static final Matiere matiere = Matiere(
    id: 'micro_ordi',
    nom: 'Microcomputer Basics',
    description:
        'Explore computing from the ground up to how a computer works inside: software, hardware, architecture, and binary encoding.',
    icone: Icons.computer_outlined,
    couleur: const Color(0xFF00BCD4),
    isAvailable: true,
    sections: [
      'Introduction & Software',
      'Computer Hardware',
      'Architecture & Encoding',
    ],
  );

  static final List<Notion> notions = [
    // --- SECTION 1 ---
    Notion(
      id: 'mo_n1',
      matiereId: 'micro_ordi',
      section: 'Introduction & Software',
      titre: 'Introduction to Computing',
      niveau: NiveauNotion.debutant,
      description: 'The absolute basics: what is a computer and how does it represent information?',
    ),
    Notion(
      id: 'mo_n2',
      matiereId: 'micro_ordi',
      section: 'Introduction & Software',
      titre: 'Computers and Applications',
      niveau: NiveauNotion.debutant,
      description: 'From supercomputers to smartphones, discover the role of software and packages.',
    ),
    Notion(
      id: 'mo_n3',
      matiereId: 'micro_ordi',
      section: 'Introduction & Software',
      titre: 'Files and Programming Languages',
      niveau: NiveauNotion.debutant,
      description: 'How data is stored and how humans communicate with machines.',
    ),
    Notion(
      id: 'mo_n4',
      matiereId: 'micro_ordi',
      section: 'Introduction & Software',
      titre: 'Peripherals',
      niveau: NiveauNotion.debutant,
      description: 'Inputs and outputs: how a computer interacts with the outside world.',
    ),

    // --- SECTION 2 ---
    Notion(
      id: 'mo_n5',
      matiereId: 'micro_ordi',
      section: 'Computer Hardware',
      titre: 'System Unit & Core Components',
      niveau: NiveauNotion.intermediaire,
      description: 'A tour inside the machine: CPU, RAM, ROM, and BIOS explained simply.',
    ),
    Notion(
      id: 'mo_n6',
      matiereId: 'micro_ordi',
      section: 'Computer Hardware',
      titre: 'Storage & Motherboard',
      niveau: NiveauNotion.intermediaire,
      description: 'The backbone of your computer and permanent storage of your data.',
    ),
    Notion(
      id: 'mo_n7',
      matiereId: 'micro_ordi',
      section: 'Computer Hardware',
      titre: 'Buses & Internal Communication',
      niveau: NiveauNotion.intermediaire,
      description: 'The information highways: how components talk to each other.',
    ),

    // --- SECTION 3 ---
    Notion(
      id: 'mo_n8',
      matiereId: 'micro_ordi',
      section: 'Architecture & Encoding',
      titre: 'Memory Architecture',
      niveau: NiveauNotion.avance,
      description: 'Understand physical and logical memory layout and Chip Select (CS) signals.',
    ),
    Notion(
      id: 'mo_n9',
      matiereId: 'micro_ordi',
      section: 'Architecture & Encoding',
      titre: 'Integer Encoding',
      niveau: NiveauNotion.avance,
      description: 'Binary magic: learn how computers count, add, and represent negative numbers.',
    ),
    Notion(
      id: 'mo_n10',
      matiereId: 'micro_ordi',
      section: 'Architecture & Encoding',
      titre: 'Real Numbers — IEEE 754',
      niveau: NiveauNotion.avance,
      description: 'The universal standard for representing floating-point numbers in binary.',
    ),
  ];

  static final List<Lecon> lecons = [
    // NOTION 1
    Lecon(
      id: 'mo_l1_1',
      notionId: 'mo_n1',
      titre: 'Fundamental Definitions',
      contenu: '''
## 1. Computer Science
**Computer science** is the science of **rational and automatic** processing of information using a computer.
It covers designing, programming, operating, and maintaining computing systems.

## 2. Computer System
A **computer system** brings together everything required to process information:
> **Computer system** = **Hardware** + **Software** + **Users**

## 3. The Computer
A computer is a programmable machine that processes information automatically.
**Did you know?** Before any processing, all data is converted into binary (sequences of `0`s and `1`s).
Internal signals are electrical states:
- **0**: off (no voltage)
- **1**: on (voltage present)

## 4. Bit and Byte
- **BIT (Binary digIT)**: The smallest unit of information (`0` or `1`).
- **BYTE (Octet)**: A group of 8 bits, the basic unit of memory capacity.

**Multiples:**
- 1 Kilobyte (KB / Ko) = 1,024 bytes
- 1 Megabyte (MB / Mo) = 1,024 KB
- 1 Gigabyte (GB / Go) = 1,024 MB
- 1 Terabyte (TB / To) = 1,024 GB
      ''',
      explicationDetaillee:
          'Imagine a computer as a huge factory full of light bulbs. Each bulb can be ON (1) or OFF (0). One bulb is a BIT. Grouping 8 bulbs together gives a BYTE, allowing 256 different patterns (enough to represent letters, digits, and symbols).',
    ),
    Lecon(
      id: 'mo_l1_2',
      notionId: 'mo_n1',
      titre: 'Number Systems & Representation',
      contenu: '''
## Why Binary?
Electronic circuits reliably distinguish only two physical states: current on (`1`) or off (`0`). That is why ALL data (text, images, sound) is represented in binary.

## Common Number Bases
1. **BASE 10 — DECIMAL (everyday use)**: Digits `0`–`9`. Example: `125 = 1×10² + 2×10¹ + 5×10⁰`.
2. **BASE 2 — BINARY (internal use)**: Digits `0`, `1`. Example: `1011(2) = 8 + 0 + 2 + 1 = 11(10)`.
3. **BASE 16 — HEXADECIMAL (programming)**: Digits `0`–`9` then `A=10, B=11, C=12, D=13, E=14, F=15`. Example: `1F(16) = 16 + 15 = 31(10)`.

## Essential Conversions
- **Decimal → Binary**: Repeatedly divide by 2 and read remainders from bottom to top.
- **Binary → Decimal**: Sum powers of 2 (`1, 2, 4, 8, 16, 32...`).
- **Binary → Hex**: Group bits in fours from the right (e.g., `1101 0110 → D6`).
      ''',
      explicationDetaillee:
          'Converting to binary is like making change using coins worth only 1, 2, 4, 8, 16, 32...\n\nTo make 13: 8 fits (5 left), 4 fits (1 left), 2 does not fit, 1 fits → `1101` in binary!',
    ),

    // NOTION 2
    Lecon(
      id: 'mo_l2_1',
      notionId: 'mo_n2',
      titre: 'Types of Computers',
      contenu: '''
## Program vs Application
- **Program**: A sequence of executable instructions.
- **Application**: A program with a user interface designed to help people complete a task.

## Categories of Machines
1. **MINICOMPUTERS (1960–1980)**: Fridge-sized machines used in universities and labs; now replaced by servers.
2. **MICROCOMPUTERS (since 1975)**: Built around a single-chip microprocessor—desktops, laptops, tablets, and smartphones!
3. **MAINFRAMES**: Powerful, ultra-reliable systems handling millions of simultaneous transactions for banks and airlines.
4. **SUPERCOMPUTERS**: The fastest machines on Earth, used for weather, DNA, and physics simulations.
      ''',
    ),
    Lecon(
      id: 'mo_l2_2',
      notionId: 'mo_n2',
      titre: 'Software & Its Characteristics',
      contenu: '''
## What is Software?
Software is a set of programs instructing hardware what to do. **Without software, hardware is an empty shell.**

**Traits:** Intangible, infinitely reproducible, modifiable, and protected by licenses.

## Two Main Families
1. **SYSTEM SOFTWARE (Operating System)**: The conductor managing hardware (CPU, RAM, screen). *Examples: Windows, Linux, macOS, Android.*
2. **APPLICATION SOFTWARE**: Everyday tools for specific tasks. *Examples: Word, Chrome, WhatsApp.*

## Licensing Models
- **Proprietary**: Closed source, often paid (Windows).
- **Open Source**: Open code, free to modify (Linux).
- **Freemium**: Free core with paid upgrades.
- **SaaS**: Cloud subscription software (Google Docs, Netflix).
      ''',
    ),
    Lecon(
      id: 'mo_l2_3',
      notionId: 'mo_n2',
      titre: 'Software Packages',
      contenu: '''
## Off-the-Shelf Packages
A software package is ready-to-use software sold broadly rather than custom-built for a single client.

### 1. Horizontal Packages
Usable by **anyone** regardless of industry (Word, Excel, Web browsers). Affordable and frequently updated, though general.

### 2. Vertical Packages
Built **specifically** for one industry or profession (pharmacy or hospital management software).

### 3. Custom Software
Developed solely for one organization's exact requirements. Perfect fit, but costly and time-consuming.
      ''',
    ),

    // NOTION 3
    Lecon(
      id: 'mo_l3_1',
      notionId: 'mo_n3',
      titre: 'Files and Data',
      contenu: '''
## Program Files (Executables)
Contain **instructions** executed by the computer. Common extensions: `.EXE` (Windows), `.APK` (Android), `.SH` (Linux).

## Data Files
Contain content created or read by users and programs: `.DOCX`, `.JPG`/`.PNG`, `.MP3`, `.MP4`.

*Golden rule:* A data file always needs a program file to be opened!
      ''',
    ),
    Lecon(
      id: 'mo_l3_2',
      notionId: 'mo_n3',
      titre: 'Programming Languages',
      contenu: '''
## The Language Pyramid
1. **Machine Language (0s & 1s)**: Only language understood directly by the CPU.
2. **Assembly Language**: Short mnemonics (`MOV`, `ADD`) representing machine instructions.
3. **High-Level Languages**: Close to English; require translation:
   - **Compiler**: Translates the whole program before execution (C, C++).
   - **Interpreter**: Translates and runs line by line (Python, JS).
4. **Frameworks**: Large toolkits giving you structure to build faster (e.g., **Flutter** uses Dart!).
      ''',
      explicationDetaillee:
          'Compiler vs Interpreter: A compiler translates an entire Japanese book into English once and prints it for you. An interpreter is a bilingual friend reading one sentence at a time aloud.',
    ),

    // NOTION 4
    Lecon(
      id: 'mo_l4_1',
      notionId: 'mo_n4',
      titre: 'Classifying Peripherals',
      contenu: '''
## What is a Peripheral?
Any device connected to the system unit to exchange information with the computer:
- **INPUT devices**: Send data INTO the computer (*Keyboard, Mouse, Microphone, Webcam, Scanner*).
- **OUTPUT devices**: Present data FROM the computer (*Monitor, Printer, Speakers*).
- **INPUT/OUTPUT devices**: Do both (*USB flash drive, External drive, Touchscreen*).
      ''',
    ),
    Lecon(
      id: 'mo_l4_2',
      notionId: 'mo_n4',
      titre: 'Printers and Scanners',
      contenu: '''
## Printer Types
1. **Inkjet**: Sprays liquid ink droplets. Cheap upfront, great for photos, pricier ink.
2. **Laser**: Uses toner fused by heat. Fast and economical for office text.
3. **Dot-matrix**: Pins strike an ink ribbon. Noisy but ideal for carbon receipts.
4. **3D Printer**: Builds real objects layer by layer from plastic.

## The Scanner
Digitizes paper documents into images (Input). Resolution is measured in **DPI** (Dots Per Inch); `300 DPI` is standard for crisp prints.
      ''',
    ),

    // NOTION 5
    Lecon(
      id: 'mo_l5_1',
      notionId: 'mo_n5',
      titre: 'Hardware Overview',
      contenu: '''
## Hardware
The physical body of the computer—everything you can touch.

The **System Unit** houses the vital organs:
- **CPU**: The brain.
- **RAM**: Short-term working memory.
- **HDD / SSD**: Long-term storage.
- **Motherboard**: The nervous system connecting everything.
- **Power Supply (PSU)**: Delivers clean electricity.
      ''',
    ),
    Lecon(
      id: 'mo_l5_2',
      notionId: 'mo_n5',
      titre: 'The Microprocessor (CPU)',
      contenu: '''
## Inside the Brain
The CPU executes instructions billions of times per second (measured in GHz):
1. **ALU (Arithmetic Logic Unit)**: Performs math (`+`, `-`, `*`, `/`) and logic (`AND`, `OR`, comparisons).
2. **CU (Control Unit)**: Fetches, decodes, and orchestrates execution.
3. **Registers**: Tiny, ultra-fast internal storage used directly during calculations.
4. **Cache (L1, L2, L3)**: Ultra-fast buffer keeping frequently used data close to the CPU.
      ''',
      explicationDetaillee:
          'Chef analogy: CPU = fast chef, Registers = cutting board right under his hands, Cache = mini-fridge beside him, RAM = pantry across the kitchen.',
    ),
    Lecon(
      id: 'mo_l5_3',
      notionId: 'mo_n5',
      titre: 'RAM Memory',
      contenu: '''
## Random Access Memory
When you open an app, the OS copies it from disk to RAM because RAM is **100× faster** than storage.
- **Volatile**: Power off = data erased completely.
- **Direct access**: Any memory cell can be read instantaneously.

**Types:**
- **SRAM (Static)**: Very fast, expensive; used in CPU Cache.
- **DRAM (Dynamic)**: Cheaper, must be refreshed continuously; main system RAM (DDR4, DDR5).
      ''',
    ),
    Lecon(
      id: 'mo_l5_4',
      notionId: 'mo_n5',
      titre: 'ROM and BIOS',
      contenu: '''
## Read-Only Memory (ROM)
Unlike RAM, ROM keeps its contents even without power (**non-volatile**).

## BIOS / UEFI
The very first program that runs when you press power, stored in a ROM/Flash chip on the motherboard:
1. Runs **POST** (Power-On Self-Test) to verify RAM and keyboard.
2. Wakes up hardware components.
3. Locates the OS (Windows, Linux, macOS) and hands off control.
      ''',
    ),

    // NOTION 6
    Lecon(
      id: 'mo_l6_1',
      notionId: 'mo_n6',
      titre: 'Storage & File Systems',
      contenu: '''
## Drives
- **HDD**: Spinning magnetic platters + mechanical arm. Affordable, huge capacity, fragile.
- **SSD**: Flash memory chips, no moving parts. Ultra-fast, silent, durable.

## File Systems
- **FAT32**: Older universal format, limited to **4 GB max per file**.
- **NTFS**: Windows standard supporting security and massive files.

Disks are split into sectors grouped into **clusters** (e.g., 4 KB)—the smallest block allocatable to a file.
      ''',
      explicationDetaillee:
          'If a FAT32 USB drive rejects a 5 GB video even with 50 GB free, reformat it as exFAT or NTFS.',
    ),
    Lecon(
      id: 'mo_l6_2',
      notionId: 'mo_n6',
      titre: 'The Motherboard',
      contenu: '''
## The Nervous System
The large circuit board connecting everything: CPU **Socket**, **RAM slots**, **PCIe slots** (GPUs), and **SATA / NVMe** storage ports.

## DMA (Direct Memory Access)
Lets a peripheral (such as a network card) transfer data directly into RAM without interrupting the CPU!
      ''',
    ),
    Lecon(
      id: 'mo_l6_3',
      notionId: 'mo_n6',
      titre: 'Expansion Cards & Power Supply',
      contenu: '''
## Expansion Cards
Plug into PCIe slots: **GPU** (3D, gaming, AI), sound cards, Wi-Fi cards.

## Power Supply Unit (PSU)
Converts hazardous `220V AC` wall power into clean low-voltage DC:
- **+12V**: Motors, fans, CPU, and GPU power.
- **+5V / +3.3V**: Logic chips, RAM, USB ports.
      ''',
    ),

    // NOTION 7
    Lecon(
      id: 'mo_l7_1',
      notionId: 'mo_n7',
      titre: 'System Buses',
      contenu: '''
## The 3 Highways
1. **Address Bus (Unidirectional)**: Tells *WHERE* to read/write. With `N` lines, the CPU addresses `2^N` cells (`32 bits = 4 GB max`).
2. **Data Bus (Bidirectional)**: Carries *WHAT* is being transferred (width: 32 or 64 bits).
3. **Control Bus**: Carries *HOW* signals: **WE** (Write Enable), **CS** (Chip Select), and **CLK** (Clock).
      ''',
      explicationDetaillee:
          'Think of a mail carrier (CPU): reads the street address (Address Bus), rings the doorbell (CS) and announces delivery (WE), then drops the letter inside (Data Bus).',
    ),

    // NOTION 8
    Lecon(
      id: 'mo_l8_1',
      notionId: 'mo_n8',
      titre: 'Memory Organization',
      contenu: '''
## Anatomy of a Chip
Memory is like numbered drawers (cells). Each cell has a unique **Address** and stores a **Word**.
`Total Capacity = Number of cells × Word size (in bits)`

## Combining Chips
- **Parallel (word expansion)**: Two 8-bit chips share the same CS signal to supply 16-bit words together.
- **Series (capacity expansion)**: Chip 1 serves the lower half of addresses; Chip 2 serves the upper half using separate CS signals.
      ''',
    ),
    Lecon(
      id: 'mo_l8_2',
      notionId: 'mo_n8',
      titre: 'Chip Select (CS) Calculation',
      contenu: '''
## Why CS Matters
If every memory chip answered at once, data bus signals would collide. An address decoder inspects the **most significant bits** (leftmost bits) to activate `CS = 1` on ONLY the matching chip.

**Example:** `1 MB` memory (`20` address lines `A0`–`A19`) split into two `512 KB` chips:
- `A19 = 0` → Chip 1 (lower half)
- `A19 = 1` → Chip 2 (upper half)
      ''',
      explicationDetaillee:
          'Just like postal codes: a sorting center glances at the first digits to route mail to the right city instantly.',
    ),

    // NOTION 9
    Lecon(
      id: 'mo_l9_1',
      notionId: 'mo_n9',
      titre: 'Unsigned and Signed Integers',
      contenu: '''
## Storing Negative Numbers: Two's Complement
Binary has no `-` symbol, so computers use **Two's Complement**.

### 3 Steps (Example: `-34` in 8 bits)
1. Write `+34` in binary: `0010 0010`
2. Invert every bit (one's complement): `1101 1101`
3. Add `1`: `1101 1110`

On 8 signed bits, the leftmost bit indicates sign (`1` = negative), giving range `-128` to `+127`.
      ''',
    ),
    Lecon(
      id: 'mo_l9_2',
      notionId: 'mo_n9',
      titre: 'Binary Arithmetic & Logic Gates',
      contenu: '''
## Binary Addition
- `0 + 0 = 0`
- `0 + 1 = 1`
- `1 + 1 = 0` (carry 1)
- `1 + 1 + carry = 1` (carry 1)

## Logic Gates (Boolean Algebra)
- **AND**: `1` only if both inputs are `1`.
- **OR**: `1` if at least one input is `1`.
- **XOR**: `1` if inputs are different (`0 XOR 1 = 1`).
- **NOT**: Flips the bit (`NOT 1 = 0`).
      ''',
    ),

    // NOTION 10
    Lecon(
      id: 'mo_l10_1',
      notionId: 'mo_n10',
      titre: 'Floating-Point Numbers',
      contenu: '''
## IEEE 754 Standard (32-bit Single Precision)
- **Bit 31 (1 bit)**: Sign (`0` = +, `1` = -).
- **Bits 30–23 (8 bits)**: Biased exponent (actual exponent `+ 127`).
- **Bits 22–0 (23 bits)**: Mantissa (fractional digits).

Formula: `± 1.Mantissa × 2^(Exponent - 127)`.
      ''',
    ),
    Lecon(
      id: 'mo_l10_2',
      notionId: 'mo_n10',
      titre: 'Binary Fractions',
      contenu: '''
## Converting `0.X` to Binary
Multiply the fractional part repeatedly by `2`:
1. `0.625 × 2 =` **1**`.25` → keep `1`
2. `0.25 × 2 =` **0**`.50` → keep `0`
3. `0.50 × 2 =` **1**`.00` → keep `1`. Done! Result: `0.101`.

## Repeating Fractions
`0.4` repeats forever in binary (`0.01100110...`). Because memory is finite, computers round—which is why `0.1 + 0.2 = 0.30000000000000004`!
      ''',
    ),
  ];

  static final List<Exercice> exercices = [
    Exercice(
      id: 'mo_ex1',
      notionId: 'mo_n1',
      question: 'Computer science is the science of _____ processing of information.',
      options: ['manual and slow', 'rational and automatic', 'analog', 'visual'],
      bonneReponseIndex: 1,
      explication: 'Official definition: rational (logical, structured) and automatic processing.',
    ),
    Exercice(
      id: 'mo_ex2',
      notionId: 'mo_n1',
      question: 'How many distinct values can 1 byte represent?',
      options: ['8', '16', '128', '256'],
      bonneReponseIndex: 3,
      explication: '1 byte = 8 bits → 2⁸ = 256 combinations.',
    ),
    Exercice(
      id: 'mo_ex3',
      notionId: 'mo_n2',
      question: 'Which computer type is used by banks for millions of simultaneous transactions?',
      options: ['Microcomputer', 'Minicomputer', 'Mainframe', 'Tablet'],
      bonneReponseIndex: 2,
      explication: 'Mainframes provide extreme reliability and massive transaction throughput.',
    ),
    Exercice(
      id: 'mo_ex4',
      notionId: 'mo_n2',
      question: 'A HORIZONTAL software package is designed for:',
      options: ['Accountants only', 'Doctors only', 'All types of users and businesses', 'Engineers only'],
      bonneReponseIndex: 2,
      explication: 'Horizontal = general-purpose (e.g., Word, Excel).',
    ),
    Exercice(
      id: 'mo_ex5',
      notionId: 'mo_n2',
      question: 'Custom software is:',
      options: ['Sold in retail stores', 'Built specifically for a single client', 'Always open source', 'Compatible with every OS'],
      bonneReponseIndex: 1,
      explication: 'Custom software targets one client\'s exact needs.',
    ),
    Exercice(
      id: 'mo_ex6',
      notionId: 'mo_n3',
      question: 'An .EXE file is a:',
      options: ['Text file', 'Image file', 'Executable program', 'Audio file'],
      bonneReponseIndex: 2,
      explication: '.EXE stands for Executable on Windows.',
    ),
    Exercice(
      id: 'mo_ex7',
      notionId: 'mo_n3',
      question: 'Which language does the CPU understand directly with zero translation?',
      options: ['Python', 'Java', 'Machine language', 'Assembly'],
      bonneReponseIndex: 2,
      explication: 'Only pure binary machine language runs natively on silicon.',
    ),
    Exercice(
      id: 'mo_ex8',
      notionId: 'mo_n4',
      question: 'A scanner is which type of peripheral?',
      options: ['Output', 'Input', 'Input/Output', 'Storage'],
      bonneReponseIndex: 1,
      explication: 'A scanner captures physical documents and sends them INTO the computer.',
    ),
    Exercice(
      id: 'mo_ex9',
      notionId: 'mo_n2',
      question: 'A VERTICAL software package is:',
      options: ['For all industries', 'Free and open source', 'Built for a specific profession or sector', 'For window management'],
      bonneReponseIndex: 2,
      explication: 'Vertical software serves one specialized field (e.g., hospital or pharmacy software).',
    ),
    Exercice(
      id: 'mo_ex10',
      notionId: 'mo_n2',
      question: 'The main role of the Operating System (OS) is to:',
      options: ['Edit Word documents', 'Manage hardware and mediate with the user', 'Browse the web', 'Store files on the hard drive'],
      bonneReponseIndex: 1,
      explication: 'The OS coordinates RAM, CPU, and peripherals.',
    ),
    Exercice(
      id: 'mo_ex11',
      notionId: 'mo_n5',
      question: 'The CPU mainly consists of:',
      options: ['RAM + ROM + Disk', 'ALU + CU + Registers + Cache', 'Motherboard + PSU + Bus', 'BIOS + Chipset + PCIe'],
      bonneReponseIndex: 1,
      explication: 'ALU, Control Unit, Registers, and Cache form the CPU core.',
    ),
    Exercice(
      id: 'mo_ex12',
      notionId: 'mo_n5',
      question: 'The ALU (Arithmetic Logic Unit) performs:',
      options: ['Permanent data storage', 'System boot', 'Math and logical operations', 'External device management'],
      bonneReponseIndex: 2,
      explication: 'The ALU is the CPU\'s internal calculator.',
    ),
    Exercice(
      id: 'mo_ex13',
      notionId: 'mo_n5',
      question: 'RAM is:',
      options: ['Non-volatile permanent storage', 'Volatile, completely cleared when powered off', 'Read-only memory', 'External USB memory'],
      bonneReponseIndex: 1,
      explication: 'RAM requires power to retain data.',
    ),
    Exercice(
      id: 'mo_ex14',
      notionId: 'mo_n5',
      question: 'What is the main difference between SRAM and DRAM?',
      options: ['SRAM is slower', 'DRAM needs no refresh', 'DRAM must be refreshed periodically; SRAM does not', 'SRAM is used for 8 GB main RAM'],
      bonneReponseIndex: 2,
      explication: 'DRAM uses capacitors that leak charge and require constant refresh; SRAM is faster and used in CPU cache.',
    ),
    Exercice(
      id: 'mo_ex15',
      notionId: 'mo_n5',
      question: 'The BIOS is stored in:',
      options: ['RAM', 'Hard drive', 'ROM/Flash memory', 'CPU cache'],
      bonneReponseIndex: 2,
      explication: 'BIOS must persist across power cycles, so it lives in ROM/Flash.',
    ),
    Exercice(
      id: 'mo_ex16',
      notionId: 'mo_n6',
      question: 'DMA (Direct Memory Access) allows:',
      options: ['Doubling CPU clock speed', 'Peripherals to access RAM without going through the CPU', 'Automatic backups', 'Linking two motherboards'],
      bonneReponseIndex: 1,
      explication: 'DMA frees the CPU during peripheral ↔ RAM transfers.',
    ),
    Exercice(
      id: 'mo_ex17',
      notionId: 'mo_n6',
      question: 'The PSU (Power Supply Unit) supplies components with:',
      options: ['220V AC directly', 'Low-voltage DC (3.3V, 5V, 12V)', 'CPU clock signal', 'Wi-Fi signal'],
      bonneReponseIndex: 1,
      explication: 'The PSU converts high-voltage AC into stable DC rails.',
    ),
    Exercice(
      id: 'mo_ex18',
      notionId: 'mo_n6',
      question: 'SATA stands for:',
      options: ['Synchronized Access Terminal Array', 'Serial Advanced Technology Attachment', 'System Allocator Transfer Algorithm', 'Storage And Transmission Adapter'],
      bonneReponseIndex: 1,
      explication: 'SATA replaced older PATA interfaces for drives.',
    ),
    Exercice(
      id: 'mo_ex19',
      notionId: 'mo_n6',
      question: 'The max size of a SINGLE file on a FAT32 USB drive is:',
      options: ['2 GB', '4 GB', '8 GB', 'Unlimited'],
      bonneReponseIndex: 1,
      explication: 'FAT32 uses 32-bit file sizes: 2³² bytes = 4 GB max.',
    ),
    Exercice(
      id: 'mo_ex20',
      notionId: 'mo_n7',
      question: 'A 20-line address bus can address at most:',
      options: ['512 KB', '1 MB', '2 MB', '4 MB'],
      bonneReponseIndex: 1,
      explication: '2²⁰ bytes = 1,048,576 bytes = 1 MB.',
    ),
    Exercice(
      id: 'mo_ex21',
      notionId: 'mo_n8',
      question: 'A 16K × 32-bit memory has a total capacity in bytes of:',
      options: ['16 KB', '32 KB', '64 KiB', '128 KiB'],
      bonneReponseIndex: 2,
      explication: '16,384 × 32 bits = 524,288 bits ÷ 8 = 65,536 bytes = 64 KiB.',
    ),
    Exercice(
      id: 'mo_ex22',
      notionId: 'mo_n8',
      question: 'How many address lines are needed to address 512 KB (byte-addressed)?',
      options: ['16 lines', '17 lines', '18 lines', '19 lines'],
      bonneReponseIndex: 3,
      explication: 'log₂(524,288) = 19 address lines.',
    ),
    Exercice(
      id: 'mo_ex23',
      notionId: 'mo_n8',
      question: 'What is the purpose of a chip\'s CS (Chip Select) signal?',
      options: ['Measure capacity', 'Select/enable one specific chip among several on the same bus', 'Compute clock speed', 'Sync the CPU'],
      bonneReponseIndex: 1,
      explication: 'CS wakes up only the addressed chip so chips don\'t conflict on the bus.',
    ),
    Exercice(
      id: 'mo_ex24',
      notionId: 'mo_n9',
      question: 'The 16-bit two\'s complement of 4BA8(16) is:',
      options: ['B457', 'B458', '4B57', 'B468'],
      bonneReponseIndex: 1,
      explication: 'Bitwise inversion gives B457; adding 1 gives B458.',
    ),
    Exercice(
      id: 'mo_ex25',
      notionId: 'mo_n9',
      question: 'In 8-bit two\'s complement, what is the hexadecimal representation of -34?',
      options: ['CE', 'DF', 'DE', 'EE'],
      bonneReponseIndex: 2,
      explication: '+34 = 00100010 → invert 11011101 → +1 = 11011110 = DEh.',
    ),
    Exercice(
      id: 'mo_ex26',
      notionId: 'mo_n9',
      question: '111010(2) + 100110(2) equals:',
      options: ['1011000', '1100000', '1010100', '1110010'],
      bonneReponseIndex: 1,
      explication: '58 + 38 = 96 = 1100000 in binary.',
    ),
    Exercice(
      id: 'mo_ex27',
      notionId: 'mo_n9',
      question: 'The logic gate "1 AND 0" outputs:',
      options: ['1', '0', 'Undefined', '2'],
      bonneReponseIndex: 1,
      explication: 'AND outputs 1 only when ALL inputs are 1.',
    ),
    Exercice(
      id: 'mo_ex28',
      notionId: 'mo_n9',
      question: 'The operation "0 XOR 1" outputs:',
      options: ['0', '1', '2', 'Undefined'],
      bonneReponseIndex: 1,
      explication: 'XOR outputs 1 whenever the inputs differ.',
    ),
    Exercice(
      id: 'mo_ex29',
      notionId: 'mo_n10',
      question: 'In IEEE 754 single precision (32-bit), the exponent bias is:',
      options: ['63', '127', '128', '255'],
      bonneReponseIndex: 1,
      explication: 'With 8 exponent bits, bias = 2^(8-1) - 1 = 127.',
    ),
    Exercice(
      id: 'mo_ex30',
      notionId: 'mo_n10',
      question: 'The binary representation of the decimal fraction 0.4 is:',
      options: ['Exact and finite', 'Impossible to compute', 'Infinite repeating binary fraction', 'Always 0'],
      bonneReponseIndex: 2,
      explication: '0.4 repeats forever in binary (0.01100110...), requiring rounding.',
    ),
  ];
}
