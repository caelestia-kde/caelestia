#include "cachingimageprovider.hpp"

#include <qfileinfo.h>
#include <qimage.h>
#include <qimagereader.h>
#include <qloggingcategory.h>
#include <qmutex.h>
#include <qthreadpool.h>

#include <memory>

#include "imagecacher.hpp"

Q_LOGGING_CATEGORY(lcCProv, "caelestia.images.cacheprovider", QtInfoMsg)

namespace caelestia::images {

namespace {

// Cache entries are stored at a quantised size, so scale the decoded image back
// to exactly what the item asked for before handing it to the texture factory.
QImage atRequestedSize(QImage image, const QSize& requestedSize) {
    if (image.isNull() || requestedSize.isEmpty() || image.size() == requestedSize)
        return image;

    return image.scaled(requestedSize, Qt::IgnoreAspectRatio, Qt::FastTransformation);
}

struct LoadResult {
    QImage image;
    QString error;
};

// Runs on a thread-pool thread. It only touches its arguments, never the response:
// Qt owns the response and deletes it as soon as the requesting Image goes away or
// changes source, which can happen while this is still running.
LoadResult loadImage(const QString& id, const QSize& requestedSize, ImageCacher::FillMode fillMode) {
    LoadResult result;

    QString path = QString::fromUtf8(id.toUtf8().percentDecoded());
    if (!path.startsWith(QLatin1Char('/')))
        path.prepend(QLatin1Char('/'));

    if (!QFileInfo::exists(path)) {
        result.error = QStringLiteral("Source file does not exist: ") + path;
        qCWarning(lcCProv).noquote() << result.error;
        return result;
    }

    QSize size = requestedSize;
    const bool needsW = size.width() <= 0;
    const bool needsH = size.height() <= 0;

    if (needsW && needsH) {
        qCDebug(lcCProv).noquote() << "Given source size is invalid, returning original:" << path;
        result.image = QImage(path);
        if (result.image.isNull()) {
            result.error = QStringLiteral("Failed to decode source: ") + path;
            qCWarning(lcCProv).noquote() << result.error;
        }
        return result;
    }

    if (needsW || needsH) {
        const QImageReader sourceReader(path);
        const QSize sourceSize = sourceReader.size();
        if (!sourceSize.isValid() || sourceSize.isEmpty()) {
            result.error = QStringLiteral("Could not determine source size for: ") + path;
            qCWarning(lcCProv).noquote() << result.error;
            return result;
        }

        if (needsW)
            size.setWidth(qRound(size.height() * sourceSize.width() / static_cast<qreal>(sourceSize.height())));
        else
            size.setHeight(qRound(size.width() * sourceSize.height() / static_cast<qreal>(sourceSize.width())));
    }

    const auto cachePath = ImageCacher::cachePathFor(path, size, fillMode);
    if (!cachePath.isEmpty()) {
        QImageReader cacheReader(cachePath);
        if (cacheReader.canRead()) {
            result.image = atRequestedSize(cacheReader.read(), size);
            if (!result.image.isNull()) {
                ImageCacher::noteAccess(cachePath);
                return result;
            }
        }

        ImageCacher::runJob(path, cachePath, size, fillMode);

        QImageReader built(cachePath);
        if (built.canRead()) {
            result.image = atRequestedSize(built.read(), size);
            if (!result.image.isNull()) {
                ImageCacher::noteAccess(cachePath);
                return result;
            }
        }
    }

    QImageReader coldReader(path);
    coldReader.setAutoTransform(true);
    if (fillMode == ImageCacher::FillMode::Stretch) {
        coldReader.setScaledSize(size);
    } else {
        const QSize source = coldReader.size();
        if (source.isValid() && !source.isEmpty()) {
            const Qt::AspectRatioMode mode =
                fillMode == ImageCacher::FillMode::Crop ? Qt::KeepAspectRatioByExpanding : Qt::KeepAspectRatio;
            coldReader.setScaledSize(source.scaled(size, mode));
        }
    }

    result.image = coldReader.read();
    if (result.image.isNull())
        result.image = QImage(path);
    if (result.image.isNull()) {
        result.error = QStringLiteral("Failed to decode source: ") + path;
        qCWarning(lcCProv).noquote() << result.error;
    }
    return result;
}

class CachingImageResponse;

// The worker's only way back to its response. The response clears `response` in its
// destructor while holding `mutex`, so the worker either posts its result before
// destruction begins (and ~QObject then discards that pending event) or finds null and
// drops the result. It never posts to, or writes into, a deleted response.
struct ResponseLink {
    QMutex mutex;
    CachingImageResponse* response = nullptr;
};

class CachingImageResponse final : public QQuickImageResponse {
public:
    CachingImageResponse(const QString& id, const QSize& requestedSize, ImageCacher::FillMode fillMode)
        : m_link(std::make_shared<ResponseLink>()) {
        m_link->response = this;

        QThreadPool::globalInstance()->start([link = m_link, id, requestedSize, fillMode]() {
            LoadResult result = loadImage(id, requestedSize, fillMode);

            const QMutexLocker locker(&link->mutex);
            if (!link->response)
                return;

            // Queued, so finished() is emitted on the response's own thread, after
            // requestImageResponse() has returned and Qt has connected to it. The
            // response is the context object, so the call is dropped if it is deleted
            // before the event is delivered.
            CachingImageResponse* const response = link->response;
            QMetaObject::invokeMethod(
                response,
                [response, result]() {
                    response->deliver(result);
                },
                Qt::QueuedConnection);
        });
    }

    ~CachingImageResponse() override {
        const QMutexLocker locker(&m_link->mutex);
        m_link->response = nullptr;
    }

    [[nodiscard]] QQuickTextureFactory* textureFactory() const override {
        return QQuickTextureFactory::textureFactoryForImage(m_image);
    }

    [[nodiscard]] QString errorString() const override { return m_error; }

private:
    void deliver(const LoadResult& result) {
        m_image = result.image;
        m_error = result.error;
        emit finished();
    }

    std::shared_ptr<ResponseLink> m_link;
    QImage m_image;
    QString m_error;
};

} // namespace

CachingImageProvider::CachingImageProvider(FillMode fillMode)
    : m_fillMode(fillMode) {}

QQuickImageResponse* CachingImageProvider::requestImageResponse(const QString& id, const QSize& requestedSize) {
    return new CachingImageResponse(id, requestedSize, m_fillMode);
}

} // namespace caelestia::images
