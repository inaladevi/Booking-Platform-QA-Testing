# QA Engineer take-home assessment: Devi Inala

Candidate: Devi Inala. Role: QA Engineer (Fresher), Algohire Technologies.

**Walkthrough video (3 minutes or less):** https://drive.google.com/file/d/1AGMmwltxg3tMmmqYxoB5YCBsI9YUx4vp/view?usp=sharing

## What is in this repository

| Folder or file | What it holds |
|---|---|
| `report/report.pdf` | Written report: Part 1 product brief, Part 2 exploratory sessions, Part 4 API findings, Part 6 bug reports (8), Part 7 test strategy |
| `report/bug-reports.md` | The same 8 bug reports as plain text |
| `test-cases/test-cases.csv` | Part 3: 35 test cases, with the 8 to automate first marked and explained |
| `api/collection.json` | Part 4: Postman collection (16 requests, one chained flow of 7), tokens removed |
| `sql/queries.sql` | Part 5: required queries, data audit, data-to-API tests and a bug report, each explained |
| `evidence/` | Screenshots named `web-xx` (website), `api-xx` (Postman) and `sql-xx` (query output). Bug reports list which ones they use |
| `automation/` | Empty. I did not do the bonus automation |

## Scope

- **Website:** https://automationintesting.online (the public shared site, not a local copy).
- **API:** https://restful-booker.herokuapp.com, tested in the Postman desktop app.
- **Data:** the provided PostgreSQL database, run on dbfiddle.uk (https://dbfiddle.uk/bXd5g2Aj).
- Tested on Sat 5 and Sun 6 December 2026, IST.

## Environment

Google Chrome 158.0.8127.108 (arm64), macOS Sequoia 15.7.3, MacBook Air 13-inch (M4), Postman desktop app.

## Known gaps (stated honestly)

- I did not replay the website's own `/ui-api/booking` request in Postman. The report says what I saw in the browser only.
- I verified token authentication with the Cookie method only, not Basic auth, and I did not test a token on the wrong endpoint.
- The bonus automation is not included.
- The website and API are shared and reset often. Some evidence shows data that no longer exists.

## Use of AI tools

- I used Claude (an AI assistant) to guide me through the work, to draft the first version of the 35 test cases, and to help format the report and bug reports.
- All testing, screenshots, requests and queries are my own. I ran every request and query myself.
- I checked each claim against my own screenshots, and removed or corrected the ones I could not confirm (for example the Ping status code).
- I can explain every test case, bug, query and request in this repository.
- No tokens, passwords or real personal data are in this repository.