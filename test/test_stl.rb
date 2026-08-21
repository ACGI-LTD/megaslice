# Tests for the STL writer, run outside SketchUp against SketchUp's own Ruby.
#
# The parts that are easy to get wrong - the inch-to-millimetre conversion,
# accumulating transformations down a group tree, and the winding flip on
# mirrored components - are all pure logic, so they can be tested with stubs
# rather than by opening SketchUp and eyeballing an export.

$failures = []

def check(name, actual, expected)
  ok = if expected.is_a?(Float) && actual.is_a?(Float)
         (actual - expected).abs < 1e-6
       else
         actual == expected
       end
  $failures << "#{name}: got #{actual.inspect}, expected #{expected.inspect}" unless ok
  puts format("  %-52s %s", name, ok ? "OK" : "FAIL")
end

# --------------------------------------------------------------- stubs --- #
# Only what stl.rb actually touches, behaving as SketchUp's classes do.

# SketchUp's Point3d returns Length, a Float that knows about units. Nothing
# outside SketchUp has that, so the stub adds the one method the exporter
# uses. Confined to the tests - the shipped code never patches core classes.
class Float
  def to_mm
    self * 25.4
  end
end

module Geom
  class Vector3d
    attr_reader :x, :y, :z
    def initialize(x, y, z)
      @x = x.to_f
      @y = y.to_f
      @z = z.to_f
    end

    def cross(o)
      Vector3d.new(@y * o.z - @z * o.y, @z * o.x - @x * o.z, @x * o.y - @y * o.x)
    end

    # SketchUp overloads % as the dot product.
    def %(o)
      @x * o.x + @y * o.y + @z * o.z
    end
  end

  class Point3d
    attr_reader :x, :y, :z
    def initialize(x, y, z)
      @x = x.to_f
      @y = y.to_f
      @z = z.to_f
    end

    def transform(t)
      t.apply(self)
    end
  end

  # 3x3 basis plus a translation, which is all the app uses.
  class Transformation
    attr_reader :m, :t

    def initialize(m = nil, t = nil)
      @m = m || [[1.0, 0, 0], [0, 1.0, 0], [0, 0, 1.0]]
      @t = t || [0.0, 0.0, 0.0]
    end

    def self.scaling(sx, sy, sz)
      new([[sx.to_f, 0, 0], [0, sy.to_f, 0], [0, 0, sz.to_f]])
    end

    def self.translation(x, y, z)
      new(nil, [x.to_f, y.to_f, z.to_f])
    end

    def xaxis; Vector3d.new(@m[0][0], @m[1][0], @m[2][0]); end
    def yaxis; Vector3d.new(@m[0][1], @m[1][1], @m[2][1]); end
    def zaxis; Vector3d.new(@m[0][2], @m[1][2], @m[2][2]); end

    def apply(p)
      Point3d.new(
        @m[0][0] * p.x + @m[0][1] * p.y + @m[0][2] * p.z + @t[0],
        @m[1][0] * p.x + @m[1][1] * p.y + @m[1][2] * p.z + @t[1],
        @m[2][0] * p.x + @m[2][1] * p.y + @m[2][2] * p.z + @t[2]
      )
    end

    # self applied after other, matching SketchUp's parent * child order.
    def *(o)
      m = Array.new(3) { |i| Array.new(3) { |j|
        (0..2).inject(0.0) { |s, k| s + @m[i][k] * o.m[k][j] }
      } }
      t = Array.new(3) { |i|
        (0..2).inject(@t[i]) { |s, k| s + @m[i][k] * o.t[k] }
      }
      Transformation.new(m, t)
    end
  end
end

module Sketchup
  def self.platform; :platform_win; end

  class Mesh
    def initialize(polygons); @polygons = polygons; end
    def count_polygons; @polygons.length; end
    def polygon_points_at(i); @polygons[i - 1]; end     # SketchUp is 1-based
  end

  class Face
    def initialize(polygons); @mesh = Mesh.new(polygons); end
    def mesh; @mesh; end
    def hidden?; false; end
    def layer; nil; end
  end

  class Group
    attr_reader :entities, :transformation
    def initialize(entities, transformation)
      @entities = entities
      @transformation = transformation
    end
    def hidden?; false; end
    def layer; nil; end
  end

  class Definition
    attr_reader :entities
    def initialize(entities); @entities = entities; end
  end

  class ComponentInstance
    attr_reader :definition, :transformation
    def initialize(entities, transformation)
      @definition = Definition.new(entities)
      @transformation = transformation
    end
    def hidden?; false; end
    def layer; nil; end
  end
end

module ACGI
  module MegaSlice
  end
end

require File.join(File.dirname(__FILE__), "..", "acgi_megaslice", "stl")

STL = ACGI::MegaSlice::STL
P = Geom::Point3d
T = Geom::Transformation

puts "STL writer"

# ------------------------------------------------------------- units --- #
# SketchUp works in inches. Getting this wrong scales every quote by 25.4.
check("1 inch is 25.4 mm", STL.to_mm(P.new(1.0, 0, 0))[0], 25.4)
check("negative coordinates survive", STL.to_mm(P.new(-2.0, 0, 0))[0], -50.8)

# -------------------------------------------------------------- normal --- #
tri = [[0.0, 0, 0], [1.0, 0, 0], [0.0, 1.0, 0]]
check("normal of a flat triangle points up", STL.normal(tri), [0.0, 0.0, 1.0])
check("reversed winding points down", STL.normal(tri.reverse), [0.0, 0.0, -1.0])
check("degenerate triangle gives no normal",
      STL.normal([[0.0, 0, 0], [0.0, 0, 0], [0.0, 0, 0]]), [0.0, 0.0, 0.0])

# ------------------------------------------------------------ traversal --- #
# One square face, made of two triangles, one inch on a side.
square = [
  [P.new(0, 0, 0), P.new(1, 0, 0), P.new(1, 1, 0)],
  [P.new(0, 0, 0), P.new(1, 1, 0), P.new(0, 1, 0)]
]
face = Sketchup::Face.new(square)

flat = STL.collect([face], T.new)
check("a face yields its triangles", flat.length, 2)
check("and comes out in millimetres", flat[0][1][0], 25.4)

# A group carrying a translation must move its contents.
group = Sketchup::Group.new([face], T.translation(10, 0, 0))
moved = STL.collect([group], T.new)
check("group translation is applied", moved[0][0][0], 254.0)

# Nesting must accumulate, not overwrite.
outer = Sketchup::Group.new([group], T.translation(0, 5, 0))
nested = STL.collect([outer], T.new)
check("nested transforms accumulate (x)", nested[0][0][0], 254.0)
check("nested transforms accumulate (y)", nested[0][0][1], 127.0)

# A component instance behaves the same through its definition.
inst = Sketchup::ComponentInstance.new([face], T.scaling(2, 2, 2))
scaled = STL.collect([inst], T.new)
check("component scaling is applied", scaled[0][1][0], 50.8)

# The exporter is handed a starting transformation - the edit context the
# selection came from. If that were ignored, anything selected inside an open
# group would export at the wrong place and, under a scaled parent, the wrong
# size.
context = T.translation(4, 0, 0)
in_context = STL.collect([face], context)
check("starting transform is applied", in_context[0][0][0], 101.6)
scaled_ctx = STL.collect([face], T.scaling(3, 3, 3))
check("and a scaled context scales the result", scaled_ctx[0][1][0], 76.2)

# ------------------------------------------------------------ mirroring --- #
# A mirrored component has a negative determinant, which reverses the winding
# of everything inside it. Left alone, those faces point inward and the piece
# reads as a void rather than a solid.
mirror = T.scaling(-1, 1, 1)
check("mirror is detected", STL.flipped?(mirror), true)
check("plain transform is not", STL.flipped?(T.new), false)
check("scaling alone is not", STL.flipped?(T.scaling(2, 2, 2)), false)

upward = [[P.new(0, 0, 0), P.new(1, 0, 0), P.new(0, 1, 0)]]
up_face = Sketchup::Face.new(upward)
plain = STL.collect([up_face], T.new)
check("unmirrored normal points up", STL.normal(plain[0])[2], 1.0)

mirrored = Sketchup::ComponentInstance.new([up_face], mirror)
out = STL.collect([mirrored], T.new)
check("mirrored copy still faces outward", STL.normal(out[0])[2], 1.0)

# ---------------------------------------------------------------- file --- #
corners = [[0, 0, 0], [20, 0, 0], [20, 20, 0], [0, 20, 0],
           [0, 0, 20], [20, 0, 20], [20, 20, 20], [0, 20, 20]]
faces = [[0, 2, 1], [0, 3, 2], [4, 5, 6], [4, 6, 7],
         [0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5],
         [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7]]
cube = faces.map { |f| f.map { |i| corners[i].map(&:to_f) } }

path = File.join(ENV["TEMP"] || "/tmp", "acgi_stl_test.stl")
count = STL.write(path, cube)
check("wrote every triangle", count, 12)
check("file is exactly the right size", File.size(path), STL.expected_bytes(12))

data = File.open(path, "rb") { |f| f.read }
check("header is 80 bytes then a count", data[80, 4].unpack("V").first, 12)
check("header names the exporter", data[0, 4], "ACGI")
first = data[84, 48].unpack("e12")
check("vertices survive the round trip", first[3..11].max, 20.0)
check("binary record is 50 bytes", (File.size(path) - 84) / 12, 50)

# Signed volume by the divergence theorem. An inward-wound cube is watertight,
# consistent and exactly the right size - the sign is the only thing that
# gives it away, and downstream it reads as a hole rather than a solid.
signed = cube.inject(0.0) { |sum, tri|
  a, b, c = tri
  sum + (a[0] * (b[1] * c[2] - b[2] * c[1]) -
         a[1] * (b[0] * c[2] - b[2] * c[0]) +
         a[2] * (b[0] * c[1] - b[1] * c[0])) / 6.0
}
check("cube volume is 8000 mm3", signed, 8000.0)
check("and positive, so it faces outward", signed > 0, true)

puts
if $failures.empty?
  puts "ALL OK"
else
  puts "#{$failures.length} FAILURE(S):"
  $failures.each { |f| puts "  #{f}" }
end
$failures.length
