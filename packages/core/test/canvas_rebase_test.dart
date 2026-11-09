import 'package:kairos_core/kairos_core.dart';
import 'package:test/test.dart';

void main() {
  const a = CanvasElement(id: 'el-1', type: ElementType.ellipse, x: 0, y: 0);
  const b = CanvasElement(id: 'el-2', type: ElementType.rectangle, x: 5, y: 5);
  const c = CanvasElement(id: 'el-9', type: ElementType.diamond, x: 9, y: 9);
  CanvasState canvas(List<CanvasElement> elements) => CanvasState(elements);

  test('no edits here: the stored canvas as is', () {
    final stored = canvas([b, a]);
    expect(
      rebaseCanvas(base: canvas([a, b]), local: canvas([a, b]), remote: stored),
      stored,
    );
  });

  test('nothing changed elsewhere: the edits as they are', () {
    final local = canvas([b, a.copyWith(x: 1)]);
    expect(
      rebaseCanvas(base: canvas([a, b]), local: local, remote: canvas([a, b])),
      local,
    );
  });

  test('an element added elsewhere is kept, in front', () {
    final result = rebaseCanvas(
      base: canvas([a]),
      local: canvas([a, b]),
      remote: canvas([a, c]),
    );
    expect(result.elements.map((e) => e.id), ['el-1', 'el-2', 'el-9']);
  });

  test('changes elsewhere stand for elements not edited here', () {
    final result = rebaseCanvas(
      base: canvas([a, b]),
      local: canvas([a, b.copyWith(y: 50)]),
      remote: canvas([a.copyWith(x: 70), b]),
    );
    expect(result.byId('el-1')!.x, 70);
    expect(result.byId('el-2')!.y, 50);
  });

  test('a removal elsewhere stands; a removal here too', () {
    final result = rebaseCanvas(
      base: canvas([a, b, c]),
      local: canvas([a, b.copyWith(y: 1)]),
      remote: canvas([b, c]),
    );
    expect(result.elements.map((e) => e.id), ['el-2']);
  });

  test('an element edited here wins over the same one changed elsewhere', () {
    final result = rebaseCanvas(
      base: canvas([a]),
      local: canvas([a.copyWith(x: 1)]),
      remote: canvas([a.copyWith(x: 2)]),
    );
    expect(result.byId('el-1')!.x, 1);
  });
}
