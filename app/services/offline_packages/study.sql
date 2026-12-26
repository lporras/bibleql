-- Optional tables in the same v1 file. IDs refer to the local SQLite rows.
CREATE TABLE book_introductions (
  book_id INTEGER PRIMARY KEY REFERENCES books(id),
  introduction_html TEXT NOT NULL
);

CREATE TABLE verse_study_notes (
  verse_id INTEGER PRIMARY KEY REFERENCES verses(id),
  study_note_html TEXT NOT NULL
);
