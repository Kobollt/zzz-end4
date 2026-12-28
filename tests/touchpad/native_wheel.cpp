#include <QGuiApplication>
#include <QQuickView>
#include <QQuickItem>
#include <QWheelEvent>
#include <QTimer>
#include <QEventLoop>
#include <QPointingDevice>
#include <QTest>
#include <cmath>
#include <cstdio>

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    QQuickView view;
    view.setSource(QUrl::fromLocalFile(argv[1]));
    view.show();
    auto *root = view.rootObject();
    if (!root) return 2;

    QPointingDevice pad("pad", 10, QInputDevice::DeviceType::TouchPad,
        QPointingDevice::PointerType::Finger,
        QInputDevice::Capability::Position | QInputDevice::Capability::Scroll, 10, 0);
    QPointingDevice mouse("mouse", 11, QInputDevice::DeviceType::Mouse,
        QPointingDevice::PointerType::Generic,
        QInputDevice::Capability::Position | QInputDevice::Capability::Scroll, 1, 3);
    auto wait = [](int ms) { QEventLoop loop; QTimer::singleShot(ms, &loop, &QEventLoop::quit); loop.exec(); };
    auto send = [&](int x, QPoint pixel, QPoint angle, Qt::ScrollPhase phase,
                    bool inverted, const QPointingDevice *device) {
        QPointF p(x, 100);
        QWheelEvent event(p, view.mapToGlobal(p), pixel, angle, Qt::NoButton,
            Qt::NoModifier, phase, inverted, Qt::MouseEventNotSynthesized, device);
        static ulong timestamp = 1000;
        event.setTimestamp(timestamp += 16);
        QCoreApplication::sendEvent(&view, &event);
    };
    auto reset = [&] { QMetaObject::invokeMethod(root, "reset"); wait(5); };
    int failures = 0;
    auto check = [&](const char *name, const char *property, double expected) {
        const double actual = root->property(property).toDouble();
        const bool ok = std::abs(actual - expected) < 1.;
        std::printf("%s: %s %.2f (expected %.2f)\n", ok ? "PASS" : "FAIL", name, actual, expected);
        failures += !ok;
    };
    wait(40);
    reset(); send(100, {0, -8}, {0, -96}, Qt::ScrollUpdate, false, &pad);
    check("vertical conventional", "contentY", 520);
    reset(); send(100, {0, 8}, {0, 96}, Qt::ScrollUpdate, true, &pad);
    check("vertical natural", "contentY", 480);
    reset(); send(100, {0, 8}, {0, 96}, Qt::ScrollUpdate, false, &pad);
    check("already signed delta without inverted metadata", "contentY", 480);
    reset(); send(300, {-8, 0}, {-96, 0}, Qt::ScrollUpdate, false, &pad);
    check("horizontal conventional", "contentX", 520);
    reset(); send(300, {8, 0}, {96, 0}, Qt::ScrollUpdate, true, &pad);
    check("horizontal natural", "contentX", 480);
    reset(); send(300, {-8, 1}, {-96, 12}, Qt::ScrollUpdate, false, &pad);
    check("diagonal uses dominant horizontal axis", "contentX", 520);
    reset(); send(100, {1, 8}, {12, 96}, Qt::ScrollUpdate, true, &pad);
    check("diagonal uses dominant vertical axis", "contentY", 480);
    reset(); send(300, {0, 8}, {0, 96}, Qt::ScrollUpdate, true, &pad);
    check("vertical wheel mapping to horizontal strip", "contentX", 480);
    reset(); send(100, {0, 0}, {0, 0}, Qt::ScrollBegin, true, &pad);
    send(100, {0, 0}, {0, 0}, Qt::ScrollEnd, true, &pad);
    check("zero-delta phase events do not move", "contentY", 500);

    reset(); send(500, {}, {0, -120}, Qt::NoScrollPhase, false, &mouse); wait(500);
    double mouseDistance = root->property("referenceY").toDouble();
    if (mouseDistance <= 500) { std::puts("FAIL native reference wheel did not move"); ++failures; }
    reset(); send(100, {}, {0, -120}, Qt::NoScrollPhase, false, &mouse); wait(500);
    check("physical mouse detent matches native Flickable", "contentY", mouseDistance);
    reset(); send(100, {0, -15}, {0, -120}, Qt::NoScrollPhase, false, &pad); wait(500);
    check("mislabeled TouchPad detent retains native mouse distance", "contentY", mouseDistance);

    reset(); root->setProperty("contentY", 950); wait(20);
    send(100, {0, 8}, {0, 96}, Qt::ScrollUpdate, true, &pad);
    check("nested ListView gets natural scroll first", "nestedY", 480);
    check("outer scroll stays put for nested gesture", "contentY", 950);
    reset(); QTest::mouseClick(&view, Qt::LeftButton, Qt::NoModifier, {100, 100}); wait(20);
    check("wheel surface does not consume click", "clicked", 1);
    return failures ? 1 : 0;
}
