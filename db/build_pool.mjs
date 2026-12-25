// node db/build_pool.mjs <เวอร์ชัน>  แปลง pool-vN.txt เป็น pool-vN.sql
// รูปแบบแต่ละบรรทัด: หมวด|คำถาม|คำตอบ/ชื่อเรียกอื่น,คำตอบ,...
import fs from 'node:fs'
const v = Number(process.argv[2])
if (!Number.isInteger(v) || v < 1) throw Error('ใส่เลขเวอร์ชัน เช่น node db/build_pool.mjs 3')
const file = `${import.meta.dirname}/pool-v${v}`
const rows = fs.readFileSync(file + '.txt', 'utf8').trim().split('\n').map((l, i) => {
  const [cat, body, ans] = l.split('|').map(x => x?.trim())
  if (!cat || !body || !ans) throw Error(`บรรทัด ${i + 1} ไม่ครบ 3 ช่อง`)
  return { cat, body, ans: ans.split(',').map(a => a.split('/').map(w => w.trim())) }
})
const errors = [], bodies = new Set()
for (const r of rows) {
  if (bodies.has(r.body)) errors.push('คำถามซ้ำ: ' + r.body)
  bodies.add(r.body)
  const seen = new Set()
  for (const w of r.ans.flat()) {
    if (!w || w.length > 40 || seen.has(w)) errors.push(`คำตอบว่าง ยาวเกิน หรือซ้ำ: ${r.body} > ${w}`)
    seen.add(w)
  }
}
if (errors.length) throw Error('\n' + errors.join('\n'))
fs.writeFileSync(file + '.sql', `-- คลังเวอร์ชัน ${v}: รันซ้ำได้ ไม่ล้างคำถามหรือสถิติเดิม
do $seed$
declare q jsonb; a jsonb; qid int; aid bigint;
begin
  for q in select * from jsonb_array_elements($pool$${JSON.stringify(rows)}$pool$::jsonb) loop
    insert into wordgame.questions(category, body, version) values (q->>'cat', q->>'body', ${v})
      on conflict (body) do update set category = excluded.category returning id into qid;
    for a in select * from jsonb_array_elements(q->'ans') loop
      select l.answer_id into aid from wordgame.aliases l
        where l.question_id = qid and l.norm in (select wordgame.norm(w) from jsonb_array_elements_text(a) w) limit 1;
      if aid is null then
        insert into wordgame.answers(question_id, label, seeded) values (qid, a->>0, true) returning id into aid;
      else
        update wordgame.answers set seeded = true where id = aid and not seeded;
      end if;
      insert into wordgame.aliases select qid, wordgame.norm(w), aid from jsonb_array_elements_text(a) w on conflict do nothing;
    end loop;
  end loop;
end $seed$;
`)
console.log(`v${v}: ${rows.length} คำถาม ${rows.reduce((n, r) => n + r.ans.length, 0)} คำตอบ`)
