import '../../../core/models/notion.dart';
import '../../../core/models/lecon.dart';

/// English translation of the built-in Algorithms course.
/// Preserves exact same IDs (`algo_n*`, `algo_l*`) and French pseudocode syntax
/// so student SQLite progress and the built-in interpreter stay 100% compatible.
class AlgoCoursDataEn {
  static final List<Notion> notions = [
    Notion(id: 'algo_n1', matiereId: 'algo', titre: 'Introduction to Algorithms', niveau: NiveauNotion.debutant, description: 'The fundamentals of algorithms and why they matter.'),
    Notion(id: 'algo_n2', matiereId: 'algo', titre: 'Variables and Data Types', niveau: NiveauNotion.debutant, description: 'Store and manipulate information.'),
    Notion(id: 'algo_n3', matiereId: 'algo', titre: 'Conditions', niveau: NiveauNotion.debutant, description: 'Make decisions in your code.'),
    Notion(id: 'algo_n4', matiereId: 'algo', titre: 'Loops', niveau: NiveauNotion.debutant, description: 'Repeat actions efficiently.'),
    Notion(id: 'algo_n5', matiereId: 'algo', titre: 'Arrays', niveau: NiveauNotion.intermediaire, description: 'Manage collections of data.'),
    Notion(id: 'algo_n6', matiereId: 'algo', titre: 'Functions and Procedures', niveau: NiveauNotion.intermediaire, description: 'Modularize your code.'),
    Notion(id: 'algo_n7', matiereId: 'algo', titre: 'Recursion', niveau: NiveauNotion.intermediaire, description: 'Functions that call themselves.'),
    Notion(id: 'algo_n8', matiereId: 'algo', titre: 'Sorting Algorithms', niveau: NiveauNotion.avance, description: 'Order data in different ways.'),
    Notion(id: 'algo_n9', matiereId: 'algo', titre: 'Search Algorithms', niveau: NiveauNotion.avance, description: 'Find an element quickly.'),
    Notion(id: 'algo_n10', matiereId: 'algo', titre: 'Complexity and Optimization', niveau: NiveauNotion.avance, description: 'Make your algorithms faster and leaner.'),
  ];

  static final List<Lecon> lecons = [
    // NOTION 1
    Lecon(id: 'algo_l1_1', notionId: 'algo_n1', titre: 'What is an algorithm?', contenu: '''### Formal definition
An **algorithm** is a finite, precise sequence of instructions designed to solve a problem or produce a result.

The word comes from the Persian mathematician **Al-Khwarizmi**. It is the foundation of all computer science: before writing a single line of code in any programming language, you design the algorithm.

### A simple analogy
A **cooking recipe** is a great example of an algorithm!
- **Ingredients**: Input data
- **Recipe steps**: Precise instructions
- **Finished dish**: The returned result (Output)

### The 3 fundamental properties
- **Finite**: It must always stop eventually.
- **Clear and unambiguous**: Every step must be precisely defined (Measure "200g of flour", not "add some flour").
- **General**: An algorithm should solve a whole family of similar problems.

Algorithms teach you to think logically independently of any specific programming language.'''),
    Lecon(id: 'algo_l1_2', notionId: 'algo_n1', titre: 'Structure of an algorithm', contenu: '''A complete algorithm is written in three main parts (keywords remain in French pseudocode for the built-in interpreter):

```
Algorithme MonPremierAlgo      // 1. Header: Name
Var
   // 2. Declarations: list of variables
Début
   // 3. Body: step-by-step instructions
Fin
```

The keyword **Début** marks the starting point of execution and **Fin** marks the end.'''),
    Lecon(id: 'algo_l1_3', notionId: 'algo_n1', titre: 'Input / Output', contenu: '''To interact with the user, use two essential instructions:

**Lire(variable)**: Asks the user to enter data from the keyboard.
**Ecrire(text)**: Displays a result on screen.

*Practical example:*
```
Algorithme Bonjour
Var
   prenom : Chaîne ;
Début
   Ecrire("What is your name?")
   Lire(prenom)
   Ecrire("Hello ", prenom, "!")
Fin
```'''),

    // NOTION 2
    Lecon(id: 'algo_l2_1', notionId: 'algo_n2', titre: 'What is a variable?', contenu: '''Think of a **variable** as a labeled box that holds a value in memory.
Each variable has a specific **Type** defining what can be stored inside:
- **Entier** (Integer): A whole number (e.g., 5, -12).
- **Réel** (Real): A decimal number (e.g., 3.14).
- **Chaîne** (String): Text (e.g., "Hello").
- **Caractère** (Character): A single letter (e.g., 'A').
- **Booléen** (Boolean): True (`Vrai`) or False (`Faux`).'''),
    Lecon(id: 'algo_l2_2', notionId: 'algo_n2', titre: 'Assignment', contenu: '''Use the **←** symbol (or `<-`) to store a value inside a variable.

*Examples:*
```
age ← 18     // 'age' receives the value 18
prix ← 12.5  // 'prix' receives 12.5
```

⚠️ Note: Assignment always flows from **right to left**.
`x ← x + 1` takes the current value of `x`, adds 1, and stores the result back into `x`.'''),
    Lecon(id: 'algo_l2_3', notionId: 'algo_n2', titre: 'Expressions', contenu: '''An expression combines values and variables using operators.

**Standard math operators:**
`+` (Addition), `-` (Subtraction), `*` (Multiplication), `/` (Division).

**Special integer operators:**
- **DIV**: Integer division quotient (e.g., `10 DIV 3 = 3`)
- **MOD**: Remainder of integer division (e.g., `10 MOD 3 = 1`)'''),

    // NOTION 3
    Lecon(id: 'algo_l3_1', notionId: 'algo_n3', titre: 'If ... Then (Si ... Alors)', contenu: '''Conditions let your algorithm run specific blocks only when a situation holds.

In everyday life: *If it rains, Then I take an umbrella.*

*Pseudocode syntax:*
```
Si (age >= 18) Alors
   Ecrire("You are an adult.")
FinSi
```
The block between `Alors` and `FinSi` runs only if the condition is `Vrai` (true).'''),
    Lecon(id: 'algo_l3_2', notionId: 'algo_n3', titre: 'If ... Then ... Else (Si ... Alors ... Sinon)', contenu: '''When there is an alternative path, add **Sinon**:

```
Si (nombre MOD 2 = 0) Alors
   Ecrire("Even number")
Sinon
   Ecrire("Odd number")
FinSi
```

The computer takes only one of the two branches—never both!'''),
    Lecon(id: 'algo_l3_3', notionId: 'algo_n3', titre: 'Compound conditions', contenu: '''Sometimes one condition is not enough. Use logical operators: **ET** (AND — all conditions must be true), **OU** (OR — at least one true), and **NON** (NOT — negates the condition).

```
Si (moyenne >= 10 ET absence < 5) Alors
   Ecrire("Year passed")
FinSi
```

Here, a student fails if their average is below 10 **or** absences reach 5 or more, because BOTH criteria must be met.'''),

    // NOTION 4
    Lecon(id: 'algo_l4_1', notionId: 'algo_n4', titre: 'While loop (Tant que ... Faire)', contenu: '''A loop **repeats** one or more instructions.
The `Tant que` loop repeats while its condition remains true.

*Example (count to 3):*
```
i ← 1
Tant que (i <= 3) Faire
   Ecrire(i)
   i ← i + 1
FinTantQue
```

⚠️ **Watch out:** Always make sure the condition eventually becomes false, or you will trigger an infinite loop!'''),
    Lecon(id: 'algo_l4_2', notionId: 'algo_n4', titre: 'For loop (Pour ... à ... Faire)', contenu: '''When you know **exactly** how many times to repeat, the `Pour` loop is ideal. It automatically manages the counter.

*Example (print "Hello" 5 times):*
```
Pour i ← 1 à 5 Faire
   Ecrire("Hello")
FinPour
```
This is commonly used to iterate through a fixed range or array.'''),
    Lecon(id: 'algo_l4_3', notionId: 'algo_n4', titre: 'Repeat ... Until (Répéter ... Jusqu\'à)', contenu: '''Unlike `Tant que` (which checks *before* executing), `Répéter` runs the body at least once and checks the condition *afterward*.

*Key idea:* It stops as soon as the condition becomes **True**.

```
Répéter
   Ecrire("Enter a valid 4-digit PIN:")
   Lire(pin)
Jusqu'à (pin >= 1000 ET pin <= 9999)
```'''),

    // NOTION 5
    Lecon(id: 'algo_l5_1', notionId: 'algo_n5', titre: 'Declaring an array', contenu: '''Instead of declaring 100 separate variables for student grades, an **Array** (`Tableau`) is like a cabinet with numbered drawers storing elements of the same type.

*Standard form:*
```
Var
   T : Tableau[1..5] de Entier ;
```
This array has 5 slots. Access slot 3 with `T[3]`.
`T[3] ← 15` stores `15` in the third slot of `T`.'''),
    Lecon(id: 'algo_l5_2', notionId: 'algo_n5', titre: 'Iterating through an array', contenu: '''Combine an array with a `Pour` loop to process every element!

*Sum elements of an array T of size 5:*
```
somme ← 0
Pour i ← 1 à 5 Faire
   somme ← somme + T[i]
FinPour
Ecrire("Sum is: ", somme)
```'''),
    Lecon(id: 'algo_l5_3', notionId: 'algo_n5', titre: 'Finding the maximum', contenu: '''Assume the first element is the maximum, then compare it against every remaining element:

```
max ← T[1]
Pour i ← 2 à 5 Faire
   Si (T[i] > max) Alors
      max ← T[i]
   FinSi
FinPour
Ecrire("Maximum is ", max)
```'''),

    // NOTION 6
    Lecon(id: 'algo_l6_1', notionId: 'algo_n6', titre: 'Subprograms', contenu: '''When an algorithm grows large, split it into smaller reusable pieces:
- **Function (`Fonction`)**: Works like a calculator—takes inputs and returns **ONE result**.
- **Procedure (`Procédure`)**: Performs a sequence of actions (e.g., printing a menu) without returning a value.'''),
    Lecon(id: 'algo_l6_2', notionId: 'algo_n6', titre: 'Function syntax', contenu: '''A function typically accepts **parameters** (input variables).

```
Fonction Carre(n : Entier) : Entier
Début
   Retourner n * n ;
Fin
```
Call it later with `resultat ← Carre(5)` — `resultat` becomes `25`.'''),
    Lecon(id: 'algo_l6_3', notionId: 'algo_n6', titre: 'Local and global scope', contenu: '''Variables declared **inside** a function (local variables) exist **only** while that function executes, and are destroyed when it ends.

If both the main program and a function declare a variable named `x`, they are two separate boxes that happen to share a label. Changing `x` inside the function will not affect the main program's `x`!'''),

    // NOTION 7
    Lecon(id: 'algo_l7_1', notionId: 'algo_n7', titre: 'What is recursion?', contenu: '''A **recursive** function is a function that calls itself!

Like Russian nesting dolls, it breaks a complex problem down into smaller instances of the same problem.

⚠️ **Essential:** It MUST have a stopping condition (the **base case**), or it will call itself forever and crash.'''),
    Lecon(id: 'algo_l7_2', notionId: 'algo_n7', titre: 'Example: Factorial', contenu: '''The factorial of N (written N!) is `N × (N-1) × ... × 1`, or equivalently `N * Factorial(N - 1)`.

```
Fonction Factorielle(n : Entier) : Entier
Début
   Si (n = 1 OU n = 0) Alors
      Retourner 1 ; // Base case!
   Sinon
      Retourner n * Factorielle(n - 1) ;
   FinSi
Fin
```'''),
    Lecon(id: 'algo_l7_3', notionId: 'algo_n7', titre: 'Pros and cons', contenu: '''**Pros:** Very clean and close to mathematical definitions; ideal for trees and nested structures.

**Cons:** Uses extra memory because each active call waits until the base case returns. For large values, a `Pour` loop is often faster and safer.'''),

    // NOTION 8
    Lecon(id: 'algo_l8_1', notionId: 'algo_n8', titre: 'Bubble Sort', contenu: '''Ordering data (**sorting**) is fundamental in computer science.
Bubble Sort repeatedly swaps adjacent elements if they are out of order so the largest values "bubble up" to the end.

*Complexity:* Slow on large lists (`O(n²)`).'''),
    Lecon(id: 'algo_l8_2', notionId: 'algo_n8', titre: 'Bubble Sort example', contenu: '''Complete algorithm:
```
Pour i ← 1 à taille-1 Faire
   Pour j ← 1 à taille-i Faire
      Si (T[j] > T[j+1]) Alors
         temp ← T[j]
         T[j] ← T[j+1]
         T[j+1] ← temp
      FinSi
   FinPour
FinPour
```
`temp` is a temporary variable required to swap two values without overwriting one.'''),
    Lecon(id: 'algo_l8_3', notionId: 'algo_n8', titre: 'Insertion Sort', contenu: '''Insertion Sort mimics how a card player sorts cards in hand: pick the next element and shift it left until it reaches its rightful spot among the already-sorted elements.

It is much faster than Bubble Sort on nearly sorted lists.'''),

    // NOTION 9
    Lecon(id: 'algo_l9_1', notionId: 'algo_n9', titre: 'Linear Search', contenu: '''The simplest search: inspect each slot from first to last until you find the target value.

*Problem:* In a phone book of 5 million entries, searching near the end requires nearly 5 million checks.'''),
    Lecon(id: 'algo_l9_2', notionId: 'algo_n9', titre: 'Binary Search', contenu: '''**Strict prerequisite:** The array MUST already be **SORTED**.

Look straight at the middle element (e.g., `5` in `[1, 3, 5, 7, 9, 11]`). If searching for `9`, you know it must be in the right half, so you discard the entire left half. Repeat until found. This "Divide and Conquer" approach is dramatically faster.'''),

    // NOTION 10
    Lecon(id: 'algo_l10_1', notionId: 'algo_n10', titre: 'Complexity (Big O)', contenu: '''Computer science measures efficiency using asymptotic growth (`O(...)`), not a stopwatch.

- **O(1)**: Constant time (instant regardless of input size).
- **O(n)**: Linear time (10× more data ≈ 10× slower; e.g., Linear Search).
- **O(n²)**: Quadratic time (10× more data ≈ 100× slower; e.g., Bubble Sort).
- **O(log n)**: Logarithmic time (extremely efficient; e.g., Binary Search).'''),
  ];
}
