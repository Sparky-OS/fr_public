// Stereo Werkkzeug, the KDE editor: the glyph browser. A glyph is a small exact drawing a procedure calls in a
// few bytes: the browser shows this machine's fonts, the fonts of drawings first, and a font's glyphs as the
// Text operator draws them; "Place as a Seed" lays the chosen glyph on a page of its own as a named procedure.
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#pragma once

#include "fonts.h"

#include <QList>
#include <QTimer>
#include <QWidget>

class QCheckBox;
class QComboBox;
class QLabel;
class QLineEdit;
class QListWidget;
class QPushButton;

class GlyphBrowser : public QWidget
{
    Q_OBJECT
public:
    explicit GlyphBrowser(QWidget *parent = nullptr);

    QComboBox *fontBox() const { return m_fonts; }
    QListWidget *grid() const { return m_grid; }
    QCheckBox *onlyDrawings() const { return m_only; }
    QLineEdit *filter() const { return m_filter; }
    QLabel *about() const { return m_about; }
    QLabel *glyphFacts() const { return m_facts; }
    QPushButton *placeButton() const { return m_place; }
    QPushButton *lookAgainButton() const { return m_look; }
    /// The font shown, and the character chosen in it (0: none).
    QString fontKey() const;
    quint32 character() const;
    /// Shows this font and chooses this character in it. False when the font is not on this machine.
    bool choose(const QString &key, quint32 character);
    /// How many glyph pictures are still to be drawn.
    int pending() const { return m_pending.size(); }
    void reload();

Q_SIGNALS:
    /// The person asks for the chosen glyph as a seed: the font's place in the index, the character.
    void placeAsked(quint32 fontIndex, quint32 character, const QString &glyphName);
    void lookAgainAsked();

protected:
    void resizeEvent(QResizeEvent *event) override;

private:
    /// The two sentences under the grid get the height their words need at the panel's width, so that the panel
    /// scrolls in a short dock instead of cutting a sentence.
    void fitSentences();

    void showFont();
    void showGlyph();
    void drawSome();

    QComboBox *m_fonts;
    QCheckBox *m_only;
    QLineEdit *m_filter;
    QListWidget *m_grid;
    QLabel *m_about;
    QLabel *m_facts;
    QPushButton *m_place;
    QPushButton *m_look;
    QList<FontView> m_list;
    QList<int> m_pending; // rows of the grid whose picture is not drawn yet
    QTimer m_draw;
};
