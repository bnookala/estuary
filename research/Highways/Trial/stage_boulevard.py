"""Give the city and its road shader the extra lanes of a district boulevard."""


def apply_boulevard(patch, shader):
    patch('UrbanFabric', 'let widened=trial.promoted, frontageZone=',
          'let boulevardWidths=trial.boulevardWidths, widened=trial.promoted, frontageZone=')
    for road in ('road', 'e.road'):
        patch('UrbanFabric', f'max(widened.contains({road}) ? 15.2:0,',
              f'max(boulevardWidths[{road}] ?? 0,widened.contains({road}) ? 15.2:0,')
    # Preserve junction cutbacks, tapering, and the standard two-lane markings.
    source = shader.read_text()
    stripe = 'abs(abs(v.local.x)-3.5)<.11 && fract(v.local.z/10.)<.39'
    assert source.count(stripe) == 1
    shader.write_text(source.replace(stripe, '''(abs(abs(v.local.x)-3.5)<.11 ||
           (v.size.x>=25. && abs(abs(v.local.x)-7.)<.11)) && fract(v.local.z/10.)<.39'''))
