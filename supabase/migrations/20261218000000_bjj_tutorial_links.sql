-- Add technique videos to the paid BJJ sessions.
--
-- plans.html sold "Video demonstrations" as a Warrior feature while tutorial
-- links existed on 11 free pages and none of the 80 paid ones -- the paid tier
-- had strictly fewer videos than the free one. That claim was removed rather
-- than left false; these links are the first step to earning it back.
--
-- Links chosen by Brody, who trains. Each is inserted into one drill card,
-- anchored on that card's unique status div so it cannot land in the wrong
-- drill, and skipped if the link is already present so re-running is safe.
--
-- The markup carries its own inline styles on purpose: the premium page
-- shells have no .tutorial-link CSS (that lives only in the beginner pages),
-- and this HTML is injected into whichever page asks for it, so it has to
-- stand on its own.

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

  -- slug, drill-card status anchor, video url, link title
  rows constant text[][] := array[
    ['bjj_intermediate_a',
     '<div class="drill-status" id="guardStatus" onclick="completeDrill(''guard'')">○</div></div>',
     'https://www.youtube.com/watch?v=6oo323AQ0JI',
     'Closed Guard Sweeps'],
    ['bjj_intermediate_a',
     '<div class="drill-status" id="triangleStatus" onclick="completeDrill(''triangle'')">○</div></div>',
     'https://www.youtube.com/watch?v=20j7LcZ5xRY',
     'Triangle Choke Setups'],
    ['bjj_intermediate_b',
     '<div class="drill-status" id="backStatus" onclick="completeDrill(''back'')">○</div></div>',
     'https://www.youtube.com/watch?v=dd0e1Z4kKl4',
     'Back Mount Entries'],
    ['bjj_advanced_a',
     '<div class="drill-status" id="legStatus" onclick="completeDrill(''leg'')">○</div></div>',
     'https://www.youtube.com/watch?v=_IxtobCktAQ',
     'Leg Lock Entries'],
    ['bjj_advanced_b',
     '<div class="drill-status" id="retStatus" onclick="completeDrill(''ret'')">○</div></div>',
     'https://www.youtube.com/watch?v=URGwWYwdoAs',
     'Guard Retention']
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
       -- Already linked: leave it, so this migration is safe to re-run.
       and position(r[3] in html) = 0;

    get diagnostics touched = row_count;
    if touched = 0 then
      -- Loud rather than silent: a missed anchor means the drill markup
      -- changed and the link quietly went nowhere.
      raise warning 'no row updated for % (anchor not found, or link already present)', r[1];
    end if;
  end loop;
end $$;
