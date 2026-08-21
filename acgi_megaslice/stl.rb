# Binary STL writer.
#
# SketchUp bundles an STL exporter, but going through it would mean giving up
# control of the two things that actually matter here: exporting only what is
# selected, and the unit conversion. SketchUp works in inches internally and
# Mega Slice works in millimetres, and a silent 25.4x error would produce a
# confident quote for the wrong object. Writing the file directly is forty
# lines and removes the dependency.

module ACGI
  module MegaSlice
    module STL
      # Walk entities, flattening groups and components into world-space
      # triangles in millimetres.
      #
      # transformation carries the accumulated placement down the tree. A
      # mirrored component has a negative determinant, which reverses the
      # winding of every triangle inside it - so those get flipped back, or
      # the piece arrives inside out and reads as a hole rather than a solid.
      def self.collect(entities, transformation, out = [])
        flipped = flipped?(transformation)
        entities.each do |entity|
          next if entity.respond_to?(:hidden?) && entity.hidden?
          next if entity.respond_to?(:layer) && entity.layer && !entity.layer.visible?

          case entity
          when Sketchup::Face
            mesh = entity.mesh
            1.upto(mesh.count_polygons) do |i|
              points = mesh.polygon_points_at(i)
              next unless points.length == 3
              triangle = points.map { |p| to_mm(p.transform(transformation)) }
              triangle.reverse! if flipped
              out << triangle
            end
          when Sketchup::Group
            collect(entity.entities, transformation * entity.transformation, out)
          when Sketchup::ComponentInstance
            collect(entity.definition.entities,
                    transformation * entity.transformation, out)
          end
        end
        out
      end

      def self.flipped?(transformation)
        x = transformation.xaxis
        y = transformation.yaxis
        z = transformation.zaxis
        (x.cross(y) % z) < 0            # % is dot product on Geom::Vector3d
      end

      # Length#to_mm rather than multiplying by 25.4 ourselves: it is the
      # unit API SketchUp provides, and it cannot drift from what the rest of
      # SketchUp thinks a millimetre is.
      def self.to_mm(point)
        [point.x.to_mm, point.y.to_mm, point.z.to_mm]
      end

      def self.normal(triangle)
        a, b, c = triangle
        ux = b[0] - a[0]
        uy = b[1] - a[1]
        uz = b[2] - a[2]
        vx = c[0] - a[0]
        vy = c[1] - a[1]
        vz = c[2] - a[2]
        nx = (uy * vz) - (uz * vy)
        ny = (uz * vx) - (ux * vz)
        nz = (ux * vy) - (uy * vx)
        length = Math.sqrt((nx * nx) + (ny * ny) + (nz * nz))
        return [0.0, 0.0, 0.0] if length < 1e-12
        [nx / length, ny / length, nz / length]
      end

      # Binary rather than ASCII: a large SketchUp model runs to millions of
      # triangles, where ASCII is roughly five times the size and slower to
      # write and to read back.
      def self.write(path, triangles)
        File.open(path, "wb") do |file|
          file.write(["ACGI Mega Slice - exported from SketchUp"].pack("a80"))
          file.write([triangles.length].pack("V"))
          triangles.each do |triangle|
            values = normal(triangle) + triangle.flatten
            file.write(values.pack("e12"))    # 'e' is little-endian float32
            file.write([0].pack("v"))         # attribute byte count
          end
        end
        triangles.length
      end

      # What the file should weigh, used to prove the write came out right.
      def self.expected_bytes(count)
        84 + (count * 50)
      end
    end
  end
end
