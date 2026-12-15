import os
import pya

lv = pya.LayoutView.current()

if lv is None:
  pya.QMessageBox.warning(
      pya.Application.instance().main_window(),
      "No Layout Open",
      "Please open a layout view before exporting.",
  )
else:
  # Open a Save File dialog defaulting to the Desktop
  default_dir = os.path.join(os.path.expanduser("~"), "Desktop", "gds_view.png")
  filename = pya.QFileDialog.getSaveFileName(
      pya.Application.instance().main_window(),
      "Export High-Res View",
      default_dir,
      "PNG Image (*.png)",
  )

  # Proceed only if user didn't click Cancel
  if filename:
    if not filename.lower().endswith(".png"):
      filename += ".png"

    view_box = lv.box()
    width = 8000
    height = int(round(width * view_box.height() / view_box.width()))

    lv.save_image_with_options(
        filename,
        width,
        height,
        0,  # linewidth (0 = default)
        2,  # oversampling (1, 2, or 3)
        0,  # resolution (0 = default)
        view_box,  # exact region currently visible
        False,  # keep current GUI layers/colors
    )
