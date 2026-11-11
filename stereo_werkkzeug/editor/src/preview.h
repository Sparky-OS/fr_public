// Stereo Werkkzeug, the KDE editor: the live picture of the selected operator. The core draws it in a process
// of its own (swz-draw), inside the memory and time limits, so a slow or crashing operator never holds or
// harms the window.
// Licence: BSD 2-clause, see ../../LICENSE.txt. The operators are Farbrausch's.
#pragma once

#include "document.h"

#include <QImage>
#include <QTimer>
#include <QWidget>

class QLabel;
class QLineEdit;
class QProcess;
class KMessageWidget;

class Preview : public QWidget
{
    Q_OBJECT
public:
    explicit Preview(Document *doc, QWidget *parent = nullptr);
    ~Preview() override;

    void setOperator(quint32 id);
    void setLimits(int memoryMb, double seconds);
    void setTextHandsOn(bool on);
    /// Off (the first setting): the colours as they are. On: the picture over a checked ground, through its alpha.
    void setShowAlpha(bool on);
    /// The SHA-256 of the picture now shown (width and height as two 32-bit numbers, then the RGBA bytes: the
    /// checksum `wz manifest` prints), or empty while there is none.
    QString checksum() const { return m_checksum; }
    QString refusal() const { return m_refusal; }
    bool busy() const { return m_process != nullptr; }
    QImage image() const { return m_image; }
    /// Where the drawing program is; empty when it was not found (then the preview says so).
    static QString drawProgram();

Q_SIGNALS:
    /// A drawing ended: with a picture, or with a sentence.
    void settled();

protected:
    void resizeEvent(QResizeEvent *event) override;

private:
    void start();
    void finished(int exitCode, bool crashed);
    void say(const QString &sentence);
    void showImage();

    Document *m_doc;
    quint32 m_id = 0;
    int m_memoryMb = 256;
    double m_seconds = 30;
    bool m_textHandsOn = false;
    bool m_showAlpha = false;
    QProcess *m_process = nullptr;
    QTimer m_limit;
    QTimer m_soon;
    bool m_stoppedByLimit = false;
    QImage m_image;
    QString m_checksum;
    QString m_refusal;
    QLabel *m_picture;
    QLabel *m_facts;
    QLineEdit *m_sum;
    KMessageWidget *m_message;
};
