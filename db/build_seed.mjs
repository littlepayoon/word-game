// สร้าง 02_seed.sql จาก pool.txt  (รูปแบบ: หมวด|คำถาม|คำตอบ/ชื่อเรียกอื่น,คำตอบ,...)
import fs from 'node:fs'
const dir = import.meta.dirname
const rows = fs.readFileSync(dir + '/pool.txt', 'utf8').trim().split('\n').map(l => {
  const [cat, body, ans] = l.split('|')
  return { cat, body, ans: ans.split(',').map(a => a.split('/')) }
})
for (const r of rows) {
  const seen = new Set()
  for (const w of r.ans.flat()) { if (seen.has(w)) throw Error('ซ้ำ: ' + r.body + ' ' + w); seen.add(w) }
}
fs.writeFileSync(dir + '/02_seed.sql', `do $seed$
declare q jsonb; a jsonb; qid int; aid bigint;
begin
  for q in select * from jsonb_array_elements($pool$${JSON.stringify(rows)}$pool$::jsonb) loop
    insert into wordgame.questions(category, body) values (q->>'cat', q->>'body') returning id into qid;
    for a in select * from jsonb_array_elements(q->'ans') loop
      insert into wordgame.answers(question_id, label, seeded) values (qid, a->>0, true) returning id into aid;
      insert into wordgame.aliases select qid, wordgame.norm(w), aid from jsonb_array_elements_text(a) w on conflict do nothing;
    end loop;
  end loop;
end $seed$;
`)
console.log(rows.length, 'questions', rows.reduce((n, r) => n + r.ans.length, 0), 'answers')
