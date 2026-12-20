import '../../../core/models/exercice.dart';

/// English translation of the built-in Algorithms exercises.
/// Keeps exact same IDs (`algo_n*_e*`) and French pseudocode syntax for the interpreter.
class AlgoExercicesDataEn {
  static final List<Exercice> exercices = [
    // NOTION 1 - Intro
    Exercice(
      id: 'algo_n1_e1', notionId: 'algo_n1', type: TypeExercice.qcm,
      question: 'What is an algorithm?',
      choixQcm: ['A complete programming language', 'A precise sequence of instructions to solve a problem', 'A hardware component of a PC', 'A computer virus'],
      reponseAttendue: 'A precise sequence of instructions to solve a problem',
      explication: 'Algorithmic thinking is independent of programming languages (Python/Java); it is a blueprint for solving problems.',
    ),
    Exercice(
      id: 'algo_n1_e2', notionId: 'algo_n1', type: TypeExercice.qcm,
      question: 'Which instruction is used to display a result?',
      choixQcm: ['Lire', 'Ecrire', '←', 'Retourner'],
      reponseAttendue: 'Ecrire',
      explication: 'Ecrire() prints output to the screen, while Lire() reads user input.',
    ),
    Exercice(
      id: 'algo_n1_e3', notionId: 'algo_n1', type: TypeExercice.qcm,
      question: 'Which two fundamental properties must a good algorithm have?',
      choixQcm: ['Finite and Precise', 'Slow and Random', 'Infinite and Dynamic', 'Complex and Magical'],
      reponseAttendue: 'Finite and Precise',
      explication: 'An algorithm must be Finite (terminate eventually) and Precise (every step unambiguous).',
    ),

    // NOTION 2 - Variables
    Exercice(
      id: 'algo_n2_e1', notionId: 'algo_n2', type: TypeExercice.qcm,
      question: 'What is the final numeric value of x?\n\nx ← 3\nx ← x + 2',
      choixQcm: ['3', '5', '2', '6'],
      reponseAttendue: '5',
      explication: 'x initially holds 3. Then x + 2 (3 + 2 = 5) is stored back into x.',
    ),
    Exercice(
      id: 'algo_n2_e2', notionId: 'algo_n2', type: TypeExercice.qcm,
      question: 'Which type stores the text "Hello"?',
      choixQcm: ['Entier', 'Réel', 'Chaîne', 'Booléen'],
      reponseAttendue: 'Chaîne',
      explication: 'A string (Chaîne de caractères) is used to store any sequence of text.',
    ),
    Exercice(
      id: 'algo_n2_e3', notionId: 'algo_n2', type: TypeExercice.editeur,
      question: 'Declare an integer variable "x", assign it 10, and display "x".',
      codeInitial: 'Algorithme MonAffichage\nVar\n   // complete here\nDébut\n   \nFin',
      reponseAttendue: 'N/A (evaluated via execution)',
      explication: 'Example:\nVar x : Entier;\nDébut\n  x ← 10\n  Ecrire(x)\nFin',
    ),

    // NOTION 3 - Conditions
    Exercice(
      id: 'algo_n3_e1', notionId: 'algo_n3', type: TypeExercice.qcm,
      question: 'What does the "Sinon" (Else) block do?',
      choixQcm: ['Runs when the condition is False', 'Checks another mathematical expression', 'Deletes the variable', 'Triggers an infinite loop'],
      reponseAttendue: 'Runs when the condition is False',
      explication: 'Sinon is the fallback branch executed when the initial condition is not satisfied.',
    ),
    Exercice(
      id: 'algo_n3_e2', notionId: 'algo_n3', type: TypeExercice.editeur,
      question: 'Read an integer from the user and display "Positive" if > 0, otherwise "Negative or zero".',
      codeInitial: 'Algorithme VerifSigne\nVar n: Entier;\nDébut\n   Lire(n)\n   // complete conditions\nFin',
      reponseAttendue: '',
      explication: 'Si (n > 0) Alors Ecrire("Positive") Sinon Ecrire("Negative or zero") FinSi',
    ),
    Exercice(
      id: 'algo_n3_e3', notionId: 'algo_n3', type: TypeExercice.qcm,
      question: 'What distinguishes ET (AND) from OU (OR)?',
      choixQcm: ['ET requires ALL conditions to be true', 'OU requires ALL conditions to be true', 'ET needs only one true condition', 'They work identically'],
      reponseAttendue: 'ET requires ALL conditions to be true',
      explication: 'With ET (AND), every condition must be true simultaneously. With OU (OR), at least one true condition suffices.',
    ),

    // NOTION 4 - Loops
    Exercice(
      id: 'algo_n4_e1', notionId: 'algo_n4', type: TypeExercice.qcm,
      question: 'Which loop always runs AT LEAST once?',
      choixQcm: ['Pour ... à', 'Tant que ... Faire', 'Répéter ... Jusqu\'à', 'None of them'],
      reponseAttendue: 'Répéter ... Jusqu\'à',
      explication: 'Because the condition in Jusqu\'à is checked at the end, the body executes at least once.',
    ),
    Exercice(
      id: 'algo_n4_e2', notionId: 'algo_n4', type: TypeExercice.editeur,
      question: 'Display all even numbers from 1 to 20 inclusive.',
      codeInitial: 'Algorithme Pairs\nVar i: Entier;\nDébut\n   \nFin',
      reponseAttendue: '',
      explication: 'Pour i ← 1 à 20 Faire\n  Si (i MOD 2 = 0) Alors\n    Ecrire(i)\n  FinSi\nFinPour',
    ),
    Exercice(
      id: 'algo_n4_e3', notionId: 'algo_n4', type: TypeExercice.qcm,
      question: 'Inside "Pour i ← 1 à 5", should you manually write "i ← i + 1"?',
      choixQcm: ['Yes, always mandatory.', 'Only when i is odd.', 'No, the loop increments i automatically.', 'It makes no difference.'],
      reponseAttendue: 'No, the loop increments i automatically.',
      explication: 'Unlike Tant que, the Pour loop updates its counter automatically. Changing it manually introduces bugs.',
    ),

    // NOTION 5 - Arrays
    Exercice(
      id: 'algo_n5_e1', notionId: 'algo_n5', type: TypeExercice.qcm,
      question: 'How do you access the 3rd element of an array T?',
      choixQcm: ['T(3)', 'T[3]', 'T{3}', 'T-3'],
      reponseAttendue: 'T[3]',
      explication: 'Array indices are placed inside square brackets in most algorithmic notations.',
    ),
    Exercice(
      id: 'algo_n5_e2', notionId: 'algo_n5', type: TypeExercice.editeur,
      question: 'Compute and display the sum of the 5 grades stored in array tab.',
      codeInitial: 'Algorithme SommeTab\nVar\n   tab : Tableau[1..5] de Entier\n   somme, i: Entier\nDébut\n   tab[1]←10  tab[2]←12  tab[3]←8  tab[4]←14  tab[5]←15\n   somme ← 0\n   \nFin',
      reponseAttendue: '',
      explication: 'Pour i ← 1 à 5 Faire\n somme ← somme + tab[i]\nFinPour\nEcrire(somme)',
    ),
    Exercice(
      id: 'algo_n5_e3', notionId: 'algo_n5', type: TypeExercice.qcm,
      question: 'What happens if you try to read T[6] on an array indexed from 1 to 5?',
      choixQcm: ['An "Index out of bounds" error', 'Reads the first element instead', 'Creates a new T[6] slot automatically', 'Returns 0 by default'],
      reponseAttendue: 'An "Index out of bounds" error',
      explication: 'Accessing past the declared bounds triggers an index-out-of-bounds error.',
    ),

    // NOTION 6 - Functions
    Exercice(
      id: 'algo_n6_e1', notionId: 'algo_n6', type: TypeExercice.qcm,
      question: 'What is the fundamental difference between a Function and a Procedure?',
      choixQcm: ['A Function returns a value; a Procedure does not.', 'A Function cannot take parameters.', 'A Procedure uses no CPU resources.', 'A Procedure must be written at the end.'],
      reponseAttendue: 'A Function returns a value; a Procedure does not.',
      explication: 'A Function returns a result using Retourner, while a Procedure executes actions without returning a value.',
    ),
    Exercice(
      id: 'algo_n6_e2', notionId: 'algo_n6', type: TypeExercice.editeur,
      question: 'Write a function addition(a, b) returning the sum of the two numbers.',
      codeInitial: 'Fonction addition(a : Entier, b : Entier) : Entier\nDébut\n  \nFin',
      reponseAttendue: '',
      explication: 'Simply write: Retourner a + b;',
    ),
    Exercice(
      id: 'algo_n6_e3', notionId: 'algo_n6', type: TypeExercice.qcm,
      question: 'A variable declared exclusively inside a function or procedure is called...',
      choixQcm: ['Local (destroyed when it ends)', 'Global (shared everywhere)', 'Ephemeral', 'Static'],
      reponseAttendue: 'Local (destroyed when it ends)',
      explication: 'A local variable only exists during the execution of the function where it is declared.',
    ),

    // NOTION 7 - Recursion
    Exercice(
      id: 'algo_n7_e1', notionId: 'algo_n7', type: TypeExercice.qcm,
      question: 'In recursive algorithms, what is the "base case"?',
      choixQcm: ['Starting the PC', 'The stopping condition where the function stops calling itself', 'The main program block', 'An allowed infinite loop'],
      reponseAttendue: 'The stopping condition where the function stops calling itself',
      explication: 'The base case gives an immediate result (e.g., 0! = 1), preventing infinite recursion.',
    ),
    Exercice(
      id: 'algo_n7_e2', notionId: 'algo_n7', type: TypeExercice.qcm,
      question: 'What happens if a recursive function has no base case?',
      choixQcm: ['Crash (Stack Overflow)', 'Runs quietly in the background', 'Deletes your files', 'The compiler optimizes it away'],
      reponseAttendue: 'Crash (Stack Overflow)',
      explication: 'The call stack overflows and crashes the program.',
    ),
    Exercice(
      id: 'algo_n7_e3', notionId: 'algo_n7', type: TypeExercice.editeur,
      question: 'If Double(n) returns n * 2 and Super(n) returns Double(Double(n)), what does Super(5) return?',
      codeInitial: 'Algorithme Resolution\nDébut\n   Ecrire(4 * 5)\nFin',
      reponseAttendue: '',
      explication: '20',
    ),

    // NOTION 8 - Sorting
    Exercice(
      id: 'algo_n8_e1', notionId: 'algo_n8', type: TypeExercice.qcm,
      question: 'What is the worst-case time complexity of Bubble Sort?',
      choixQcm: ['O(n)', 'O(n²)', 'O(log n)', 'O(n!)'],
      reponseAttendue: 'O(n²)',
      explication: 'Bubble Sort nests two loops proportional to n, giving quadratic O(n²) complexity.',
    ),
    Exercice(
      id: 'algo_n8_e2', notionId: 'algo_n8', type: TypeExercice.qcm,
      question: 'Which sort best matches how humans sort five playing cards in hand?',
      choixQcm: ['Insertion Sort', 'Bubble Sort', 'Quick Sort', 'Shell Sort'],
      reponseAttendue: 'Insertion Sort',
      explication: 'Insertion Sort places each new item into its sorted spot among previous items, just like sorting cards.',
    ),
    Exercice(
      id: 'algo_n8_e3', notionId: 'algo_n8', type: TypeExercice.editeur,
      question: 'Display these numbers in ascending order: 30, 10, 20.',
      codeInitial: 'Algorithme Ordonner\nVar a,b,c : Entier;\nDébut\n   Ecrire(10, 20, 30)\nFin',
      reponseAttendue: '',
      explication: 'This exercise serves as a basic sandbox.',
    ),

    // NOTION 9 - Search
    Exercice(
      id: 'algo_n9_e1', notionId: 'algo_n9', type: TypeExercice.qcm,
      question: 'Binary Search strictly requires the array to be ___ first.',
      choixQcm: ['Text only', 'Deduplicated', 'Empty', 'Already sorted'],
      reponseAttendue: 'Already sorted',
      explication: 'Sorting guarantees you can safely discard half the array at each step.',
    ),
    Exercice(
      id: 'algo_n9_e2', notionId: 'algo_n9', type: TypeExercice.qcm,
      question: 'To search once for "Arthur" in 60 unsorted folders, which method makes the most sense?',
      choixQcm: ['Linear Search', 'Binary Search', 'Bubble Sort', 'Artificial Intelligence'],
      reponseAttendue: 'Linear Search',
      explication: 'Sorting 60 folders just for a single lookup takes longer than scanning from start to end.',
    ),
    Exercice(
      id: 'algo_n9_e3', notionId: 'algo_n9', type: TypeExercice.editeur,
      question: 'Find and display the index of 5 in [1, 5, 7, 9] using linear search.',
      codeInitial: 'Algorithme SearchBox\nVar T: Tableau[1..4] de Entier;\nDébut\n   T[1]←1 T[2]←5 T[3]←7 T[4]←9\n   // Output index 2\nFin',
      reponseAttendue: '',
      explication: 'Ecrire(2)',
    ),

    // NOTION 10 - Complexity
    Exercice(
      id: 'algo_n10_e1', notionId: 'algo_n10', type: TypeExercice.qcm,
      question: 'For n = 1,000,000, which search complexity is fastest without a hash table?',
      choixQcm: ['O(log n) (binary search)', 'O(n) (linear search)', 'O(n²) (quadratic)', 'O(1) (direct magic access)'],
      reponseAttendue: 'O(log n) (binary search)',
      explication: 'Binary search finds an element among 1,000,000 sorted entries in at most ~20 comparisons.',
    ),
    Exercice(
      id: 'algo_n10_e2', notionId: 'algo_n10', type: TypeExercice.qcm,
      question: 'Which letter denotes algorithmic time complexity notation?',
      choixQcm: ['Capital O (Big O)', 'Time(n)', 'Omega symbol', 'Turing estimate'],
      reponseAttendue: 'Capital O (Big O)',
      explication: 'It is formally known as Big O notation.',
    ),
    Exercice(
      id: 'algo_n10_e3', notionId: 'algo_n10', type: TypeExercice.qcm,
      question: 'What does O(1) complexity mean?',
      choixQcm: ['Execution time grows rapidly with input size', 'Execution time is constant regardless of input size', 'Always takes 1 hour', 'It is the slowest complexity'],
      reponseAttendue: 'Execution time is constant regardless of input size',
      explication: 'Constant-time operations take roughly the same time whether there are 10 items or 10 billion.',
    ),
  ];
}
