ly = RBA::Layout.new
ly.read("integration/spi_opentarget_i3c_top.gds")
top = ly.top_cell
dbu = ly.dbu
bad = 0
ly.layer_indices.each do |li|
  top.each_shape(li) do |sh|
    next unless sh.is_text?
    t = sh.text
    x, y = t.x * dbu, t.y * dbu
    offgrid = (t.x % 5 != 0) || (t.y % 5 != 0)
    out = x < 0 || x > 550 || y < 0 || y > 1110
    if offgrid || out
      puts "BAD LABEL '#{t.string}' at (#{x}, #{y}) layer=#{ly.get_info(li)}"
      bad += 1
    end
  end
end
puts "Total bad labels: #{bad}"
