-- Two more technique videos for the paid BJJ sessions.
--
-- A separate migration rather than an edit to 20261218000000: if that one has
-- already been applied anywhere, editing it would record as done and these
-- rows would never run.
--
-- Both drill cards happen to carry id="chain-card", but they live in different
-- sessions, so the slug tells them apart.

do $$
declare
  link_tpl constant text :=
    '<a href="%s" target="_blank" rel="noopener" style="display:flex;align-items:center;gap:10px;' ||
    'background:rgba(255,0,0,0.06);border:1px solid rgba(255,0,0,0.2);border-radius:8px;' ||
    'padding:12px 14px;margin-bottom:14px;text-decoration:none;">' ||
    '<div style="font-size:1.4rem;flex-shrink:0;">▶️</div><div>' ||
    '<div style="font-size:0.82rem;font-weight:700;color:var(--white);">%s</div>' ||
    '<div style="font-family:''Inter'',sans-serif;font-size:0.7rem;color:var(--muted);">Video demonstration</div>' ||
    '</div></a>';

  rows constant text[][] := array[
    -- Armbar → Triangle → Omoplata Chain: the video is the omoplata itself.
    ['bjj_intermediate_a',
     '<div class="drill-status" id="chainStatus" onclick="completeDrill(''chain'')">○</div></div>',
     'https://www.youtube.com/watch?v=t6K1eW9PugI',
     'Omoplata'],
    -- Arm-Leg Attack Chain: its own tips already name heel hook entries, so a
    -- leg-attack demonstration covers that half of the chain.
    ['bjj_advanced_a',
     '<div class="drill-status" id="chainStatus" onclick="completeDrill(''chain'')">○</div></div>',
     'https://www.youtube.com/watch?v=-6m7kyxrgRM',
     'Ankle Locks']
  ];

  r text[];
  anchor text;
  link text;
  touched int;
begin
  for i in 1 .. array_length(rows, 1) loop
    r := rows[i:i][1:4];
    anchor := r[2];
    link := format(link_tpl, r[3], r[4]);

    update public.premium_content
       set html = replace(html, anchor, anchor || link),
           updated_at = now()
     where slug = r[1]
       and position(anchor in html) > 0
       and position(r[3] in html) = 0;

    get diagnostics touched = row_count;
    if touched = 0 then
      raise warning 'no row updated for % (anchor not found, or link already present)', r[1];
    end if;
  end loop;
end $$;
