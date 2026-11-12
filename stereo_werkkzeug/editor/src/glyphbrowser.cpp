// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include "glyphbrowser.h"

#include <KLocalizedString>
#include <QCheckBox>
#include <QComboBox>
#include <QImage>
#include <QLabel>
#include <QLineEdit>
#include <QListWidget>
#include <QPushButton>
#include <QStandardItemModel>
#include <QVBoxLayout>
#include <QVector>

#include <stereo_werkkzeug.h>

namespace
{
const int characterRole = Qt::UserRole + 1;
const int nameRole = Qt::UserRole + 2;
const int fontRole = Qt::UserRole + 1;
const int side = 64;        // a glyph's picture, as the Text operator draws it
const int mostShown = 3000; // glyphs shown at once

QString codeName(quint32 character)
{
    return QStringLiteral("U+%1").arg(character, 4, 16, QLatin1Char('0')).toUpper();
}
}

void GlyphBrowser::fitSentences()
{
    // at the panel's own width: a label's width is its old one until the layout has run again
    const int wide = contentsRect().width() - (layout() ? layout()->contentsMargins().left() + layout()->contentsMargins().right() : 0);
    for (QLabel *label : {m_about, m_facts}) {
        if (label && wide > 0) {
            label->setMinimumHeight(0); // a label's height for a width is never less than its least height: measure without one
            label->setMinimumHeight(label->text().isEmpty() ? 0 : label->heightForWidth(wide));
        }
    }
}

void GlyphBrowser::resizeEvent(QResizeEvent *event)
{
    QWidget::resizeEvent(event);
    fitSentences();
}

GlyphBrowser::GlyphBrowser(QWidget *parent)
    : QWidget(parent)
{
    auto *layout = new QVBoxLayout(this);
    m_fonts = new QComboBox(this);
    m_fonts->setObjectName(QStringLiteral("glyphFont"));
    m_fonts->setAccessibleName(i18nc("@info accessible name", "Font"));
    m_fonts->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    m_fonts->setMinimumContentsLength(12);
    layout->addWidget(m_fonts);
    m_only = new QCheckBox(i18nc("@option:check", "Only drawings"), this);
    m_only->setObjectName(QStringLiteral("glyphOnlyDrawings"));
    m_only->setToolTip(i18nc("@info:tooltip", "Marked, the font's symbols, ornaments and icons are shown and its letters are left out. Unmarked, every character the font has."));
    m_only->setChecked(true);
    layout->addWidget(m_only);
    m_filter = new QLineEdit(this);
    m_filter->setObjectName(QStringLiteral("glyphFilter"));
    m_filter->setClearButtonEnabled(true);
    m_filter->setPlaceholderText(i18nc("@info:placeholder", "Search by the glyph's name or number…"));
    m_filter->setAccessibleName(i18nc("@info accessible name", "Search the glyphs"));
    layout->addWidget(m_filter);
    m_grid = new QListWidget(this);
    m_grid->setObjectName(QStringLiteral("glyphGrid"));
    m_grid->setViewMode(QListView::IconMode);
    m_grid->setIconSize(QSize(48, 48));
    m_grid->setGridSize(QSize(60, 60));
    m_grid->setUniformItemSizes(true);
    m_grid->setResizeMode(QListView::Adjust);
    m_grid->setMovement(QListView::Static);
    m_grid->setAccessibleName(i18nc("@info accessible name", "Glyphs of the font"));
    m_grid->setMinimumHeight(60 + 8); // one row of glyphs at least; the grid takes the room that is left
    // its own preferred height (a list's 192 pixels) is not asked for: inside the scroll area that height would
    // push the button below the dock's edge
    m_grid->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Ignored);
    layout->addWidget(m_grid, 1);
    // What the person needs to place a glyph comes first (the chosen glyph and the button); the font's description
    // and the look for fonts follow, and in a short dock they are reached by the panel's scroll bar.
    m_facts = new QLabel(this);
    m_facts->setObjectName(QStringLiteral("glyphFacts"));
    m_facts->setWordWrap(true);
    layout->addWidget(m_facts);
    m_place = new QPushButton(QIcon::fromTheme(QStringLiteral("list-add")), i18nc("@action:button", "Place as a Seed"), this);
    m_place->setObjectName(QStringLiteral("glyphPlace"));
    m_place->setToolTip(i18nc("@info:tooltip", "Lays the chosen glyph on a page of its own as a named procedure: the glyph, white on black. A procedure takes it through a Load operator of that name."));
    layout->addWidget(m_place);
    m_about = new QLabel(this);
    m_about->setObjectName(QStringLiteral("glyphAbout"));
    m_about->setWordWrap(true);
    m_about->setTextInteractionFlags(Qt::TextSelectableByMouse);
    layout->addWidget(m_about);
    m_look = new QPushButton(QIcon::fromTheme(QStringLiteral("view-refresh")), i18nc("@action:button", "Look for Fonts Again"), this);
    m_look->setObjectName(QStringLiteral("glyphLookAgain"));
    m_look->setToolTip(i18nc("@info:tooltip", "Reads this machine's font folders again, so that a font installed since is found. Nothing is fetched."));
    layout->addWidget(m_look);

    m_draw.setInterval(0);
    connect(&m_draw, &QTimer::timeout, this, &GlyphBrowser::drawSome);
    connect(m_fonts, &QComboBox::currentIndexChanged, this, &GlyphBrowser::showFont);
    connect(m_only, &QCheckBox::toggled, this, &GlyphBrowser::showFont);
    connect(m_filter, &QLineEdit::textChanged, this, &GlyphBrowser::showFont);
    connect(m_grid, &QListWidget::currentRowChanged, this, &GlyphBrowser::showGlyph);
    connect(m_grid, &QListWidget::itemActivated, this, [this] {
        m_place->click();
    });
    connect(m_place, &QPushButton::clicked, this, [this] {
        const QListWidgetItem *item = m_grid->currentItem();
        const QVariant font = m_fonts->currentData(fontRole);
        if (item && font.isValid()) {
            Q_EMIT placeAsked(font.toUInt(), item->data(characterRole).toUInt(), item->data(nameRole).toString());
        }
    });
    connect(m_look, &QPushButton::clicked, this, &GlyphBrowser::lookAgainAsked);
    connect(Fonts::self(), &Fonts::changed, this, &GlyphBrowser::reload);
    reload();
}

void GlyphBrowser::reload()
{
    const QString before = fontKey();
    const QSignalBlocker b(m_fonts);
    m_list = Fonts::self()->list();
    auto *model = new QStandardItemModel(m_fonts);
    auto heading = [model](const QString &title) {
        auto *item = new QStandardItem(title);
        item->setFlags(Qt::NoItemFlags); // a heading is not a font
        QFont f = item->font();
        f.setBold(true);
        item->setFont(f);
        model->appendRow(item);
    };
    bool headed = false, headedOthers = false;
    for (const FontView &f : std::as_const(m_list)) {
        if (f.ofDrawings && !headed) {
            heading(i18nc("@item:inlistbox a heading in the list of fonts", "Fonts of drawings"));
            headed = true;
        }
        if (!f.ofDrawings && !headedOthers) {
            heading(i18nc("@item:inlistbox a heading in the list of fonts", "Other fonts"));
            headedOthers = true;
        }
        auto *item = new QStandardItem(f.key);
        item->setData(f.index, fontRole);
        item->setToolTip(i18nc("@info:tooltip %1 a licence class, %2 a number, %3 a number", "Licence class: %1. %2 characters, %3 of them drawings.", Fonts::licenceShown(f.licenceClass), QLocale().toString(f.chars), QLocale().toString(f.drawings)));
        model->appendRow(item);
    }
    const QList<KnownFont> known = Fonts::knownDrawingFonts(m_list);
    if (!known.isEmpty()) {
        heading(i18nc("@item:inlistbox a heading in the list of fonts", "Fonts of drawings that are not on this machine"));
        for (const KnownFont &k : known) {
            auto *item = new QStandardItem(i18nc("@item:inlistbox %1 a font, %2 its licence class, %3 where it is published", "%1 (%2; %3)", k.family, k.licenceClass, k.source));
            item->setFlags(Qt::NoItemFlags); // named so that the person can install it; nothing is fetched
            model->appendRow(item);
        }
    }
    m_fonts->setModel(model);
    int at = -1;
    for (int i = 0; i < model->rowCount(); ++i) {
        if (model->item(i)->data(fontRole).isValid() && (at < 0 || model->item(i)->text() == before)) {
            at = i;
            if (model->item(i)->text() == before || before.isEmpty()) {
                break;
            }
        }
    }
    m_fonts->setCurrentIndex(at);
    showFont();
}

QString GlyphBrowser::fontKey() const
{
    return m_fonts->currentData(fontRole).isValid() ? m_fonts->currentText() : QString();
}

quint32 GlyphBrowser::character() const
{
    const QListWidgetItem *item = m_grid->currentItem();
    return item ? item->data(characterRole).toUInt() : 0;
}

bool GlyphBrowser::choose(const QString &key, quint32 character)
{
    const int at = m_fonts->findText(key, Qt::MatchExactly);
    if (at < 0 || !m_fonts->itemData(at, fontRole).isValid()) {
        return false;
    }
    m_only->setChecked(false);
    m_filter->clear();
    m_fonts->setCurrentIndex(at);
    for (int i = 0; i < m_grid->count(); ++i) {
        if (m_grid->item(i)->data(characterRole).toUInt() == character) {
            m_grid->setCurrentRow(i);
            m_grid->scrollToItem(m_grid->item(i));
            return true;
        }
    }
    return character == 0;
}

void GlyphBrowser::showFont()
{
    m_draw.stop();
    m_pending.clear();
    m_grid->clear();
    m_facts->clear();
    const QVariant font = m_fonts->currentData(fontRole);
    m_place->setEnabled(false);
    if (!font.isValid()) {
        const QString problem = Fonts::self()->problem();
        m_about->setText(problem.isEmpty() ? i18nc("@info", "No font is chosen.") : i18nc("@info %1 is what the core said", "This machine's fonts are not listed: %1. “Look for Fonts Again” lists them.", problem));
        fitSentences();
        return;
    }
    const quint32 index = font.toUInt();
    FontView f;
    for (const FontView &v : std::as_const(m_list)) {
        if (v.index == index) {
            f = v;
        }
    }
    QVector<quint32> characters(70000);
    const qint64 total = swz_font_chars(index, 0, characters.data(), uint32_t(characters.size()));
    const QString wanted = m_filter->text().trimmed();
    int shown = 0, matching = 0;
    char name[128];
    for (qint64 i = 0; i < qMin<qint64>(total, characters.size()); ++i) {
        const quint32 c = characters[int(i)];
        if (m_only->isChecked() && swz_char_is_drawing(c) == 0) {
            continue;
        }
        const QString glyphName = QString::fromLatin1(name, qsizetype(swz_glyph_name(index, c, name, sizeof name)));
        if (!wanted.isEmpty() && !glyphName.contains(wanted, Qt::CaseInsensitive) && !codeName(c).contains(wanted, Qt::CaseInsensitive)) {
            continue;
        }
        ++matching;
        if (shown >= mostShown) {
            continue;
        }
        auto *item = new QListWidgetItem(m_grid);
        item->setData(characterRole, c);
        item->setData(nameRole, glyphName);
        item->setToolTip(glyphName.isEmpty() ? codeName(c) : i18nc("@info:tooltip %1 a character's number, %2 the name the font gives its glyph", "%1 “%2”", codeName(c), glyphName));
        item->setSizeHint(QSize(60, 60));
        m_pending << shown;
        ++shown;
    }
    QString about = i18nc("@info %1 a font, %2 its version, %3 a licence class, %4 and %5 numbers", "%1, %2. Licence class, as the font states it: %3. %4 characters, %5 of them drawings.", f.key, f.version, Fonts::licenceShown(f.licenceClass), QLocale().toString(f.chars),
                          QLocale().toString(f.drawings));
    const QString by = !f.designer.isEmpty() ? f.designer : f.copyright;
    if (!by.isEmpty()) {
        about += QLatin1Char(' ') + i18nc("@info %1 is who made a font, in the font's own words", "By: %1", by.left(160));
    }
    if (matching > shown) {
        about += QLatin1Char(' ') + i18nc("@info %1 and %2 are numbers", "The first %1 of %2 glyphs are shown; search to find the others.", QLocale().toString(shown), QLocale().toString(matching));
    }
    m_about->setText(about);
    fitSentences();
    if (!m_pending.isEmpty()) {
        m_draw.start();
    }
}

void GlyphBrowser::drawSome()
{
    // a few pictures at a time, so that the window stays the person's while a large font is drawn
    const QVariant font = m_fonts->currentData(fontRole);
    static QVector<uchar> rgba(side * side * 4);
    for (int n = 0; n < 24 && !m_pending.isEmpty() && font.isValid(); ++n) {
        const int row = m_pending.takeFirst();
        QListWidgetItem *item = m_grid->item(row);
        if (!item) {
            continue;
        }
        // the richest form the font holds: its colours where it has them, else the outline in white
        if (swz_glyph_picture(font.toUInt(), item->data(characterRole).toUInt(), side, 0, rgba.data()) == 0) {
            const QImage picture(rgba.constData(), side, side, side * 4, QImage::Format_RGBA8888);
            item->setIcon(QIcon(QPixmap::fromImage(picture.convertToFormat(QImage::Format_RGB32))));
        }
    }
    if (m_pending.isEmpty()) {
        m_draw.stop();
    }
}

void GlyphBrowser::showGlyph()
{
    const QListWidgetItem *item = m_grid->currentItem();
    const QVariant font = m_fonts->currentData(fontRole);
    m_place->setEnabled(item && font.isValid());
    if (!item || !font.isValid()) {
        m_facts->clear();
        fitSentences();
        return;
    }
    const quint32 c = item->data(characterRole).toUInt();
    char *script = nullptr;
    size_t length = 0;
    uint32_t bytes = 0;
    if (swz_seed_script(font.toUInt(), c, 0.75f, 1, 512, &script, &length, &bytes) != 0) {
        m_place->setEnabled(false);
        m_facts->setText(i18nc("@info %1 a character's number", "%1 has no ink to place: it is a blank.", codeName(c)));
        fitSentences();
        return;
    }
    swz_free(script);
    const QString name = item->data(nameRole).toString();
    m_facts->setText(name.isEmpty() ? i18nc("@info %1 a character's number, %2 a number of bytes", "%1. As a seed its Text costs %2 bytes.", codeName(c), QLocale().toString(bytes))
                                    : i18nc("@info %1 a character's number, %2 the glyph's name, %3 a number of bytes", "%1 “%2”. As a seed its Text costs %3 bytes.", codeName(c), name, QLocale().toString(bytes)));
    fitSentences();
}
