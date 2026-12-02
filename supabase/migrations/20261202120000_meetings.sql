-- יומן הפגישות
--
-- מה היה: לכל ליד היה שדה אחד, follow_up_at, והוא שימש גם כתזכורת
-- "לחזור אליו" וגם כפגישה. אין לו שעת סיום, אי אפשר לקבוע יותר
-- מאחד לאותו אדם, ואי אפשר לקבוע פגישה למי שאינו ליד. יומן אמיתי
-- צריך טבלה משלו.
--
-- השדה follow_up_at נשאר כפי שהוא ואינו מושפע. הוא תזכורת, והיומן
-- הוא פגישות · שני דברים שונים שמוצגים זה לצד זה.
--
-- פגישות עסקיות בלבד. אין כאן אירועים אישיים ואין שיתוף עם יומן
-- חיצוני: מה שנכנס לכאן הוא מה שקשור ללקוחות.
--
-- להריץ בעורך ה-SQL של סופאבייס. הרצה חוזרת אינה מזיקה.

-- רשימת הצוות היא התנאי לכל מדיניות בפרויקט הזה, ובלעדיה הטבלה
-- הזאת הייתה נפתחת לכל מי שפתח חשבון באפליקציית "כמה יש לי".
do $$
begin
  if to_regclass('public.staff') is null
     or to_regprocedure('public.is_staff()') is null then
    raise exception using message =
      'is_staff() or the staff table is missing. Run ' ||
      '20261015120000_lock_business_tables.sql first, then this file.';
  end if;
  if not exists (select 1 from public.staff) then
    raise exception using message =
      'The staff list is empty, so this would lock you out of your own calendar.';
  end if;
end $$;

-- הסוג של leads.id אינו קבוע בין התקנות, ולכן הוא נקרא מהמסד ולא
-- מונח. זאת בדיוק התבנית שכבר בשימוש ב-wa_clicks וב-quiz_results.
do $$
declare id_type text;
begin
  select format_type(a.atttypid, a.atttypmod) into id_type
    from pg_attribute a
   where a.attrelid = 'public.leads'::regclass and a.attname = 'id' and a.attnum > 0;

  if to_regclass('public.meetings') is null then
    execute format($f$
      create table public.meetings(
        id          uuid primary key default gen_random_uuid(),

        -- פגישה משויכת לליד, ואם הלקוח אינו במערכת נשמר שם חופשי.
        -- מחיקת ליד אינה מוחקת את הפגישה · היא קרתה, והיומן מתעד אותה.
        lead_id     %s references public.leads(id) on delete set null,
        client_name text,

        title       text        not null,
        starts_at   timestamptz not null,
        ends_at     timestamptz not null,

        -- intro = שיחת היכרות · mapping = מיפוי · session = פגישת ליווי
        kind        text        not null default 'session',
        place       text,
        notes       text,
        status      text        not null default 'planned',

        created_at  timestamptz not null default now(),
        updated_at  timestamptz not null default now(),

        constraint meetings_time_ck  check (ends_at > starts_at),
        constraint meetings_kind_ck  check (kind in ('intro','mapping','session','other')),
        constraint meetings_state_ck check (status in ('planned','done','cancelled')),
        -- פגישה בלי לקוח כלל היא רשומה שאי אפשר לעשות איתה דבר.
        constraint meetings_who_ck   check (lead_id is not null
          or nullif(btrim(coalesce(client_name,'')),'') is not null)
      )$f$, id_type);
  end if;
end $$;

-- היומן נשאל תמיד לפי טווח תאריכים, ולכן זה האינדקס שנדרש.
create index if not exists meetings_starts_idx on public.meetings (starts_at);
create index if not exists meetings_lead_idx   on public.meetings (lead_id) where lead_id is not null;

-- updated_at שמתחזק את עצמו · שכחה לעדכן אותו ביד היא רק שאלה של זמן.
create or replace function public.meetings_touch() returns trigger
language plpgsql as $$
begin new.updated_at := now(); return new; end $$;

drop trigger if exists meetings_touch_trg on public.meetings;
create trigger meetings_touch_trg before update on public.meetings
  for each row execute function public.meetings_touch();

-- ─────────────────────────────────────────────── הרשאות ──
alter table public.meetings enable row level security;
revoke all on table public.meetings from anon;

do $$
declare p text;
begin
  for p in select policyname from pg_policies
            where schemaname='public' and tablename='meetings'
  loop
    execute format('drop policy %I on public.meetings', p);
  end loop;
end $$;

create policy meetings_select_staff on public.meetings
  for select to authenticated using (public.is_staff());
create policy meetings_insert_staff on public.meetings
  for insert to authenticated with check (public.is_staff());
create policy meetings_update_staff on public.meetings
  for update to authenticated using (public.is_staff()) with check (public.is_staff());
create policy meetings_delete_staff on public.meetings
  for delete to authenticated using (public.is_staff());
