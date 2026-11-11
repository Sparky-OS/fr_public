// Stereo Werkkzeug, the KDE editor: the core's sentences in the person's language.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include <QString>
#include <QStringList>

namespace Core
{
/// The core's last refusal (swz_message and its number and values), said in the person's language.
QString said();
/// A sentence of the core's catalogue by its number, with its values in its places. `english` is what the
/// core itself said; it is shown, and a warning logged, when this build's catalogue does not know the number.
QString sentence(quint32 number, const QStringList &values, const QString &english);
/// Why the editor's rules do not draw an operator (swz_why_text), in the person's language.
QString why(quint32 why);
/// How many sentences the catalogue built into the editor holds.
int catalogueSize();
}
