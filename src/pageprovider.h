#pragma once

#include <QCache>
#include <QMutex>
#include <QQuickImageProvider>

#include <memory>

#include "book.h"

// The book the window shows, shared by the backend, which replaces it, and the
// image provider, which draws from it on Qt Quick's loader threads.
struct OpenBook {
    QMutex mutex;
    std::shared_ptr<const Book> book;
    // The images last drawn from it, in KiB: some seven pages filling a 4K screen, as Qt lets go of ones so large.
    QCache<QString, QImage> drawn{256 * 1024};

    std::shared_ptr<const Book> get() {
        QMutexLocker lock(&mutex);
        return book;
    }
    void set(std::shared_ptr<const Book> next) {
        QMutexLocker lock(&mutex);
        book = std::move(next);
        drawn.clear();
    }
    QImage kept(const QString &key) {
        QMutexLocker lock(&mutex);
        const QImage *image = drawn.object(key);
        return image ? *image : QImage();
    }
    // Not kept if the book was closed or replaced while the image was drawn.
    void keep(const std::shared_ptr<const Book> &from, const QString &key, const QImage &image) {
        QMutexLocker lock(&mutex);
        if (from == book)
            drawn.insert(key, new QImage(image), image.sizeInBytes() / 1024 + 1);
    }
};

// Serves image://omaread/page/<book>/<page>[/<background>/<foreground>] for a
// paged book's pages, tinted when the colors are given, and
// image://omaread/res/<book>/<hex path> for an EPUB's images. A request for a
// book that is no longer open gets an empty image. image://omaread/grain/white
// and grain/black, needing no book, are the shelf's dithering grain.
class PageProvider : public QQuickImageProvider {
public:
    explicit PageProvider(std::shared_ptr<OpenBook> open)
        : QQuickImageProvider(QQuickImageProvider::Image, QQuickImageProvider::ForceAsynchronousImageLoading),
          m_open(std::move(open)) {}

    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

    // The image for an id, as requestImage draws it; tests call it directly.
    static QImage image(const Book &book, const QString &id, const QSize &requestedSize);
    // A tile of grain in one color, each pixel's alpha anywhere from clear to
    // solid, evenly and without pattern; the same every time.
    static QImage grain(const QColor &color);

private:
    std::shared_ptr<OpenBook> m_open;
};
