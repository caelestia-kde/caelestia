import QtQuick
import QtQuick.Shapes

// A filled rounded rectangle with independent corner radii, used for the password segments:
// the outer corners are fully round while the corners that face the neighbouring segment
// stay almost square, like the reference layout.
Shape {
    id: root

    property color fillColor: "transparent"
    property color lineColor: "transparent"
    property real lineWidth: 0

    property real radiusTopLeft: 8
    property real radiusTopRight: 8
    property real radiusBottomRight: 8
    property real radiusBottomLeft: 8

    readonly property real limit: Math.min(width, height) / 2
    readonly property real tl: Math.max(0, Math.min(radiusTopLeft, limit))
    readonly property real tr: Math.max(0, Math.min(radiusTopRight, limit))
    readonly property real br: Math.max(0, Math.min(radiusBottomRight, limit))
    readonly property real bl: Math.max(0, Math.min(radiusBottomLeft, limit))

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: root.fillColor
        strokeColor: root.lineColor
        strokeWidth: root.lineWidth
        strokeStyle: ShapePath.SolidLine
        capStyle: ShapePath.FlatCap

        startX: root.tl
        startY: 0

        PathLine { x: root.width - root.tr; y: 0 }
        PathArc { x: root.width; y: root.tr; radiusX: root.tr; radiusY: root.tr; direction: PathArc.Clockwise }
        PathLine { x: root.width; y: root.height - root.br }
        PathArc { x: root.width - root.br; y: root.height; radiusX: root.br; radiusY: root.br; direction: PathArc.Clockwise }
        PathLine { x: root.bl; y: root.height }
        PathArc { x: 0; y: root.height - root.bl; radiusX: root.bl; radiusY: root.bl; direction: PathArc.Clockwise }
        PathLine { x: 0; y: root.tl }
        PathArc { x: root.tl; y: 0; radiusX: root.tl; radiusY: root.tl; direction: PathArc.Clockwise }
    }
}
