import 'package:flutter/services.dart' show rootBundle;
import 'package:gsheets/gsheets.dart';

class GoogleSheetsApi {
  // ID of the spreadsheet
  static const _spreadsheetId = '1FHfR1oxgfjdFGh54URL4re61pyIB0mQXANQKi-6tzRk';

  // Static GSheets instance and the spreadsheet
  static GSheets? _gsheets;
  static Spreadsheet? _spreadsheet;
  static Worksheet? _userSheet;
  static Worksheet? _questionSheet;

  // Initializes the API
  // This must be called once before any other method.
  static Future<void> init() async {
    // Load credentials from the asset
    final credentialsJson = await rootBundle.loadString('credentials.json');
    
    // Initialize gsheets
    _gsheets = GSheets(credentialsJson);
    
    // Fetch the spreadsheet
    _spreadsheet = await _gsheets!.spreadsheet(_spreadsheetId);
    
    // Fetch specific worksheets
    _userSheet = _spreadsheet!.worksheetByTitle('Users');
    _questionSheet = _spreadsheet!.worksheetByTitle('Questions');

    if (_userSheet == null || _questionSheet == null) {
      throw Exception('One or more worksheets not found.');
    }
  }

  // Authenticates a user by checking the 'Users' sheet
  static Future<Map<String, dynamic>> authenticateUser(String username, String password) async {
    if (_userSheet == null) return {'authenticated': false, 'status': ''};

    // Get all rows as a list of maps
    final rows = await _userSheet!.values.map.allRows();
    if (rows == null) return {'authenticated': false, 'status': ''};

    for (final row in rows) {
      if (row['Username'] == username && row['Password'] == password) {
        return {'authenticated': true, 'status': row['Status'] ?? ''};
      }
    }
    return {'authenticated': false, 'status': ''};
  }

  // Fetches all quiz questions from the 'Questions' sheet
  static Future<List<Map<String, String>>?> getQuestions() async {
    if (_questionSheet == null) return null;

    final rows = await _questionSheet!.values.map.allRows();
    return rows;
  }

  // Updates the score for a specific user
  // Assumes the 'Users' sheet has a 'Score' column
  static Future<void> updateScore(String username, int score) async {
    if (_userSheet == null) return;

    // Find the row index for the user
    final rowIndex = await _userSheet!.values.rowIndexOf(username, inColumn: 1);
    if (rowIndex == -1) return; // User not found

    // Find the column index for the score
    // This makes it flexible if you move columns around
    final colIndex = await _userSheet!.values.columnIndexOf('Score');
    if (colIndex == -1) return; // Score column not found

    // Update the cell
    await _userSheet!.values.insertValue(score, column: colIndex, row: rowIndex);
  }

  // gets the status for a specific user
  static Future<String> getUserStatus(String username) async {
    if (_userSheet == null) return '';

    final rows = await _userSheet!.values.map.allRows();
    if (rows == null) return '';

    for (final row in rows) {
      if (row['Username'] == username) {
        return row['Status'] ?? '';
      }
    }
    return '';
  }

  // Updates the status for a specific user
  static Future<void> updateUserStatus(String username, String status) async {
    if (_userSheet == null) return;

    final rowIndex = await _userSheet!.values.rowIndexOf(username, inColumn: 1);
    if (rowIndex == -1) return;

    final colIndex = await _userSheet!.values.columnIndexOf('Status');
    if (colIndex == -1) return;

    await _userSheet!.values.insertValue(status, column: colIndex, row: rowIndex);
  }
}