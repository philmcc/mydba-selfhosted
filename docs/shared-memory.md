# Shared memory

Shared memory is the history that AI assistants connected to MyDBA build up for everyone in
your installation: what was asked, what was found, what was decided and who does what. A
colleague's assistant finds it again weeks later.

**It is on from the first start, also after an upgrade.** Before you leave it on, know this:

- **MyDBA records what assistants ask it and what it answered**, for every
  [connected assistant](ai-assistant.md), also for access tokens made before the upgrade.
- **Everyone who can sign in to this installation can read it**, members too, with an assistant
  connected to MyDBA.
- **Assistants also save conclusions and notes**, but only with a token that may save. New
  tokens may. Tokens made before the upgrade may not.
- **Saved notes are shared as they were written.** MyDBA refuses obvious passwords and keys,
  but it cannot catch every secret, and it cannot recognise personal data.
- **It stays in your stats database**, and in its backups. MyDBA sends none of it to mydba.dev.
  An assistant that reads it passes it to its own model provider, as with everything it reads
  from MyDBA.

**To turn the recording off**, an administrator opens **Settings**, finds the card **Shared
memory**, unticks **Record what assistants ask and what MyDBA answers** under **Recording and
limits**. It takes effect at once, from the next call. It deletes nothing that is there, and
people can still save notes. To stop that too, untick **Can save to shared memory** on each
token (**Settings → AI assistant access (MCP)**, **Your tokens**).

If no assistant is connected to MyDBA, nothing is recorded or saved.

## What is recorded by itself

For each call that an assistant makes to MyDBA:

- who made it and when, and the name of the tool;
- the question behind it, when the assistant passes it on, and the details it asked for, such
  as a table's name or a time range;
- the answer, or the error.

Not recorded: the rest of your conversation with the assistant, what the assistant replies to
you, access tokens, and the content of private review notes. A question that holds an obvious
password or key is left out. Long questions and large answers are cut. Of a call that reads or
writes shared memory itself, or private review notes, only its use is recorded, for shared
memory also the question, and its error if it fails.

**Questions are stored as they were asked, whatever the token.** If somebody writes a
customer's name in a question, everyone can read it there. Ask your colleagues to leave such
names out.

With the recording off, MyDBA still logs that a tool was called: who, when, which tool, the
server or database, how long it took and whether it worked. That log has no questions and no
answers, is kept for 90 days, and is older than shared memory. Only administrators can read it.

What is stored of an answer depends on the token's scope ([Choosing what the assistant can
see](ai-assistant.md#choosing-what-the-assistant-can-see)):

| Token | What is stored |
|---|---|
| `restricted_read` | The answer as the assistant got it. It has no real data values. |
| `read` | The answer without real values: numbers, times, known names, and SQL and plans with the values removed. |

## What an assistant saves

You need not ask for it. A connected assistant whose token may save is told to:

- pass on your question, so that colleagues can see what was looked at and why;
- check what colleagues found before about the same query, table or server, and to say when it
  no longer holds;
- save what you tell it at once, without asking: a decision, an action, who will do it, a
  change you made, or notes you paste. It then tells you in one line what it saved;
- save only what is about the databases, queries and servers that MyDBA monitors, or the work
  around them (application code, reports, meetings and people's tasks that concern them), and
  nothing else. Of mixed notes it saves only the part that concerns them, also in the copy of
  the notes;
- save its own conclusions too, marked as its own, so that colleagues can tell them from what
  people said;
- leave out passwords, keys, real data values, remarks about people and anything you clearly
  ask it to keep private. It saves the rest and tells you that something was left out.

This is what assistants are told, not something MyDBA can enforce. Read what was saved.

Changing alert rules and your private review notes are different: for those the assistant asks
you first.

## Who can see what

| Who | What they can do |
|---|---|
| Everyone who can sign in | Read all of it, with an assistant connected by their own token. The names of authors and of people in the notes are shown. |
| Someone whose token may save | Also save, add to any investigation, and mark any action as done. Only the author can correct or withdraw a record, with their own assistant. |
| Administrators | Also search the list of everything, delete, export, and change the settings, signed in to MyDBA. No assistant can do these, whatever its token. |

- **The words of a question asked with a `read` token** are hidden from `restricted_read`
  tokens, because they can hold real values. The rest is not: a restricted token still sees who
  asked, when, with which tool, about which query or table, and the answer without real values.
  Questions asked with a `restricted_read` token are hidden from nobody.
- **Saved notes are not hidden**: every token reads them in full, with a mark when they were
  written with a `read` token.
- **Opinions about work, with a name, are readable by everyone.** If the notes of a meeting say
  that Ana was against an index and why, that is saved with Ana's name. Assistants are told to
  leave out remarks about people, but who was for or against something counts as part of the
  decision. Take it out before you paste the notes if your team would mind.

## Never put these in it

Passwords, keys, real data values from your tables, and private remarks about people. MyDBA
refuses a text in which it recognises a password or key, but these get through, among others:

- a password in a sentence, such as "the password is" and then the word;
- a plain word after `password:`, without a digit or symbol;
- short, simple ones, such as six small letters at the end of a
  `host:port:database:user:password` line, or a quoted token of up to eight characters;
- anything encoded, or described in another language.

It also refuses some harmless notes that look like a password. The message names the field.
Write that part differently and save again.

If a password was saved, change the password first. Then have an administrator delete the entry
([Delete something](#delete-something)). A search does not look inside stored answers: see
[Find something in a stored answer](#find-something-in-a-stored-answer).

## Set your name

Set it in **Settings → Your name**: everyone who can sign in may change their own, and only
there, never through an assistant.

**The first administrator should do this after the installation.** Until then MyDBA knows only
the e-mail address, and colleagues' assistants see "name unknown". The name does not change how
you sign in, and what you saved before shows the new name too. An e-mail address, or words that
MyDBA uses itself, such as "me" or "A former user", cannot be a name. Nor can a name that
another user has, also one who was disabled.

## Work with it

**After a meeting**, paste your notes in any form. The assistant takes out what should not be
shared, keeps the rest, makes one entry for each decision and action, and then asks once about
anything it cannot match. If a colleague has already saved the same notes, it is told to add
only what is new.

**Say who will do it.** MyDBA keeps who decided something apart from who will do it. Only a
person named as the one who will do it is the owner of an action. **No named owner** means that
nobody was named. A word such as "we" or "someone" names nobody: MyDBA leaves it out, and the
assistant tells you so. In a correction too: "we will do it" takes the task from the person who
had it. When you say "I will do it", it is yours.

**Name the database.** Then the entry is found with it. Recent work that names none is listed
apart, because it may concern your database or not.

**When a change is live, say so**, even if MyDBA does not show it yet. MyDBA collects its data
periodically, so a missing index proves nothing. The assistant then gets the open actions on
the same tables, and some that name no database, and closes only what you say is done. Anyone
who may save can do that, and the history shows who did. It can be reopened.

**Before a meeting**, ask "What is going on?" or "What is going on with this database?". You
get the open work, and what was decided, changed, noted and closed in the last 14 days: the
newest five of each, and how many more there are.

**A next step or a review date is only what a person said.** What the assistant proposes itself
is kept apart, as a suggestion. It is never overdue and never a task of the team until a person
agrees.

**MyDBA stores what people say a change did. It does not itself compare performance before and
after a change.** You can ask your assistant to compare the figures that MyDBA has collected.
Check which times it compared.

## Check what was saved

Assistants make mistakes here. They sometimes miss a remark made in passing, such as "the index
is in, by the way", or name the wrong person as the owner of an action. After a meeting, and
before you rely on an entry:

1. Read the line in which the assistant says what it saved.
2. Ask "Show me what you saved, with who decided and who will do it." If it cannot show an
   entry, it was not saved.
3. Put it right:
   - **Something is missing:** say "Save that the index was created today."
   - **Your entry is wrong:** say what is right, for example "Ben will do that, not me. Correct
     the record." If it should not be there, ask to withdraw it.
   - **A colleague's entry is wrong:** ask them. Only the author can correct or withdraw a
     record, with their own assistant. You can save a note that says what is right.
   - **Something must go completely:** ask an administrator to delete it. A withdrawn record is
     marked as withdrawn, but can still be read.

Assistants differ in how well they follow all this. If yours does not save or look things up,
ask it to read the MyDBA guide on the topic `memory`, or start with one of the
[workflows](ai-assistant.md#run-a-workflow). MyDBA reminds an assistant to save only in its
answers: in a conversation in which the assistant never calls MyDBA, nothing reminds it.

## Search it

Your assistant can search what people in this installation have saved. A search finds an entry
when every word is in its text, in the name of a table, query, server or other item it is
about, in the title of its investigation, or in the name of its author or of a person it
mentions.

- **Whole words only:** `ord` does not find `orders`. English words also match in their other
  forms, so `index` finds `indexes`.
- **Names are taken exactly.** A word with an underscore, a digit or a dot in it, such as
  `orders_2026`, is a name: `orders_archive_a` does not find `orders_archive_b`. Names
  in a list, such as `orders(customer_id,created_at)`, are found in any order. Names joined by a
  slash are taken for a path and found only together, so put a space between two tables.
- **Common English words** such as "the" and "is" are ignored.
- **Other languages match word for word.** Text in a language written without spaces, such as
  Chinese or Japanese, is found poorly, because it is not split into words. Search for a table,
  server or person instead.
- **The word "public"** does not find every table in the schema `public`. Write the table's
  name, such as `public.orders`.
- **An empty answer** means that nothing saved has all the words, so try fewer. If colleagues
  looked at something that matches, the answer says how many times, and your assistant can show
  it.
- **The name of a connection** finds what was saved about that database, also when the text
  does not mention it. Ask about a database or a server to see everything saved about its
  tables, queries and settings. When your words fit the names of more than 20 connections, only
  the 20 that fit best are looked at, and the answer says how many were left out.

## Keep it in order

Everything here is in **Settings**, on the card **Shared memory**. Everyone sees there whether
it works, and their own private review notes. The rest is for administrators.

### Who can save

Tokens made before the upgrade cannot save. **Allow saving for all existing tokens** changes
that for all of them at once. To change one token, tick or untick **Can save to shared memory**
in the list of tokens. A token's owner can switch it off, but only an administrator can switch
it on again.

### How long it is kept

| What | Kept for |
|---|---|
| What people and assistants saved | Until an administrator deletes it |
| Answers that MyDBA recorded | 90 days |
| The rest of what was recorded: who asked what, and when | 400 days |

What was recorded may take 5 GB. Above that, MyDBA deletes the oldest first, but nothing of the
last 24 hours. An answer that a saved record refers to is kept, and so is the entry of a call
that is attached to a record. When entries that must stay (those, and what is less than a day
old) fill the space, new calls are recorded without their answers, and the card warns
administrators. The clean-up runs every night. Change the days and the space under **Recording
and limits**, then choose **Save limits**. Before you save a lower limit, the card says what
will be deleted.

### Delete something

Under **What is stored**, search for the entry and choose **Delete**. It cannot be undone. You
delete one entry at a time, or with **Delete its session** everything that one token's
assistant asked in one stretch of work. The search looks for any part of a text: in what was
saved, and in the questions, details, summaries and errors of recorded calls. It does **not**
look inside stored answers.

- **Deleting an investigation** deletes its records. What was recorded while people worked on
  it stays, and you can delete that next.
- **Documents stay.** Deleting a record or an investigation leaves the pasted notes it was
  drawn from, and everyone can still read them. MyDBA shows them after the deletion. If a text
  must go completely, delete those too. Deleting a document leaves the records drawn from it.
- **PostgreSQL keeps samples of the text for a while.** Its statistics for the query planner
  (`pg_stats`) hold some values of each column, and a deleted text can be among them until
  PostgreSQL next analyses the table, which it does by itself after enough changes. Only
  `STATS_DB_USER`, superusers and roles that may read these tables can see them. After
  deleting something confidential, run `ANALYZE;` in the stats database at once, as a superuser
  or as the owner of the database. If you deleted the last entry of its kind, such as
  the only document, run `ANALYZE;` again after a new one is saved: it does not renew the statistics
  of an empty table. MyDBA does not do it for you, because it would hold up
  everyone else's work with shared memory.
- **It does not reach** your backups, earlier exports, a colleague's question that repeats the
  text, or an assistant's own chat history.
- **Restoring an older backup brings back everything that was deleted since.** Delete it again
  after the restore ([Backup and
  restore](backup-and-restore.md#shared-memory-after-a-restore)).
- **A deleted note can be saved again.** MyDBA refuses only an exact repeat of the same save,
  which an assistant sends when it got no answer, and only for what was deleted within 30 days
  of being saved. The same text in a new save is accepted. Tell the person whose assistant has
  it.

### Find something in a stored answer

If something in an answer that MyDBA recorded must go, the search in Settings does not find it
by its text. Two ways lead to the entry:

- **You know roughly who asked, or what about.** Under **What is stored** choose **Activity**
  and search for the table's name or the name of the tool, such as `dbtuner_get_query_detail`.
  Each entry shows who asked and when. The search does not take a person's name for these
  entries. Your assistant does: ask "List the recorded activity of Ana on 3 March, with ids",
  and paste the id into the search.
- **You know only the text.** Choose **Export**, search the file for the text, and copy the
  `activity_id` from the line that has it. Paste that id into the search. Delete the file
  afterwards.

### Export it

**Export** gives one file with everything, one JSON object on each line. It is not encrypted:
keep it as you would a backup. When the file would be larger than 50 MB, the card shows a
command to run instead. The file is several times larger than the space used on disk.

### Private review notes

[Private review notes](ai-assistant.md#keep-a-personal-handover) stay private. Only you can
copy yours to shared memory, where everyone can read them. An administrator can neither see nor
copy them.

## If it is not available

MyDBA works without shared memory. If it could not be set up when the container started, the
card says so, and shows an administrator the reason and what to do. Restart the container
afterwards.

## What to expect

**Speed.** Measured on PostgreSQL 18 with 200,000 recorded calls and 5,000 saved records, on a
computer that was busy with other work. In five runs, the time within which 95 of 100
answers came was 8 to 16 ms longer than without shared memory. With 20 assistants asking at once
it was 17 to 125 ms longer, 57 ms in the middle run.
Most of that is the look for earlier work, which MyDBA does also with recording off. It gives
that up after a quarter of a second, so on a very busy server an answer can come without the
earlier work that exists. With 50,000 records and 200,000 calls, lists of open work, searches
and histories took less than 0.1 seconds. When all 50,000 records were less than two weeks old,
they took up to 0.9 seconds. Your server will differ.

**Assistants.** Shared memory has been tested with Claude Code only. Codex and other assistants
have not been tested with it.

**PostgreSQL.** Tested on PostgreSQL 14, 16 and 18 in containers, not on a managed database
service.
