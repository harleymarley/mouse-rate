# Settings for dmgbuild (pip install dmgbuild), used once to make Resources/dmg/DS_Store:
#   dmgbuild -s tests/dmg/layout.py "Mouse Rate" build/layout.dmg
files = ['build/Mouse Rate.app']
symlinks = {'Applications': '/Applications'}
background = 'Resources/dmg/background.tiff'
filesystem = 'HFS+'
format = 'UDZO'
window_rect = ((240, 160), (680, 486))           # with the title bar. The picture is a little taller, so no edge shows
icon_locations = {'Mouse Rate.app': (184, 170), 'Applications': (496, 170)}
icon_size = 112
text_size = 13
default_view = 'icon-view'
show_icon_preview = False
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
arrange_by = None
hide_extensions = ['Mouse Rate.app']
