# Use Markdown Architectural Decision Records

Version 1.0

## Context and Problem Statement

We want to record decisions made within our EJScreen/EJAM/EJAM-API ecosystem
in one central location, using a standard format and with relatively consistent
content. These decisions may be about infrastructure, tools, coding standards,
data structures, the use of AI, or any other issues where the team has invested
significant time and energy in coming to a decision that we believe we should
follow for the foreseeable future. Any single decision may, of course, be modified
or replaced with a later decision when experience or conditions warrant.

## Considered Options

### Where should these decision records be stored?

Our ecosystem currently includes four active GitHub repositories 
for development ([EJScreen](https://github.com/Public-Environmental-Data-Partners/EJScreen),
[EJAM](https://github.com/Public-Environmental-Data-Partners/EJAM), 
[EJAM-API](https://github.com/Public-Environmental-Data-Partners/EJAM-API), and 
[EJSCREEN-Data-Processing](https://github.com/Public-Environmental-Data-Partners/EJSCREEN-Data-Processing)) 
and relies on a variety of other repositories for deployment 
and reference. 

- We could create a `decisions` folder in each repository 
and try to segregate our decisions by which codebase they affect
most directly. But our most important decisions are likely to have
cross-codebase implications. Or not be about code at all.
- We could take this opportunity to start a new "EJScreen ecosystem" repository
that would hold our current decision documents and be the intended future home
for centralizing our codebases into a single unified repo. But having yet-another-repo 
right now seems as if it would simply make the decisions harder to find and 
more likely to be forgotten/ignored.
- We could simply pick one of the current repositories to hold the complete set
of decisions for the whole ecosystem. We would then have the option, if needed, 
of separating any decisions that clearly affect only one of the codebases
into folders within the main `decisions` folder.

### Which format and structure should these records follow?

Many legitimate formats exist. See the options considered by the 
PEDP Website team in [their ADR-0000](https://github.com/Public-Environmental-Data-Partners/website/blob/main/docs/decisions/0000-use-markdown-architectural-decision-record.md).
They settled on using the [MADR format](https://adr.github.io/madr/).

One apparent omission in the MADR format is that there is no
provision for updating/refining an ADR rather than 
replacing it whole with a later ADR. We propose adding 
a simple `m.n` version number to each ADR and allowing the
files to be modified. 
Major `m` numbers would be incremented only for substantive
changes to the original decision. 
Minor `n` numbers would be incremented for small
changes such as clarifications, fixing typos, or changes to formatting. 
(Yes, a person could probably get this information from the
git log for the file but having a visual indicator within
the text itself should reduce confusion when the text
no longer matches a person's memory of the decision.)

### What process shall we use for creating and approving ADRs?

The website team process, based on a very brief overview 
during the PEDP ToolDev bi-weekly meeting, December 2, 2026 , is:

- Developer wants to achieve and then record agreement on a decision they think
is important.
- Problem/decision details are circulated as Google Docs or in Rocket Chat threads
until the group has reached a general consensus on the decision. 
- Developer figures out the next ADR sequence number, generates 
a draft md-format document following the `nnnn-<title>.md` naming convention, 
composes the content of that file in a branch named `adr-nnnn`, and,
when ready, generates a pull request for the team to review. 
- If all is going according to plan, the pull request discussion is
limited to final refinements of the ADR write-up and doesn't devolve
back into a long discussion of the decision itself.
- When reviewed/approved, the ADR branch is merged into 
the current active development branch or main, whichever the
team agrees on.

## Decision Outcome

### What decisions qualify for Architectural Decision Records?

The MADR standard says ADRs should apply to "functional requirements of architectural
significance". Our standard for ADRs will be looser. Documented decisions may apply to 
technical architecture, operational procedures, or any other choices that the team
wants to record and communicate to its future self and to others.

### Location and folder structure

- Going forward, we will centralize storage of decision records into a single repository. But that 
does not mean that any decision-record-like files that may already exist across the repositories
need to be found, reformatted, and moved. Decisions can migrate to the new format and structure when/if
they need to be reviewed and either changed or affirmed.
- We will store all of the ecosystem ADRs within a new `decisions` folder within the existing
`planning` folder of the [EJAM repository](https://github.com/Public-Environmental-Data-Partners/EJAM/tree/main/planning). 
We've been centralizing user documentation into the EJAM repository 
over the course of our v4.2024 development, so it seems the obvious candidate for centralizing
decision records.
- We aren't placing our `decisions` folder within a `docs` folder as the website team did. 
EJAM already uses a `docs` folder, generated during the build, to store user documentation.
- We won't start out with separate folders for the different codebases. If/when a developer
proposes an ADR that seems single-purpose enough to warrant placement in a codebase-specific folder,
they can propose that structure along with the ADR contents and the team can make a decision then.

### Format

We will use an adaptation of the [MADR format](https://adr.github.io/madr/). 
That format is working for the website team, appears to fit our needs, 
and there's no obvious reason to use something different. 
Plus, consistency across
PEDP projects seems like a virtue in itself and may make it easier for future contributors
to move back and forth across PEDP projects.

We will include a `Version m.n` line immediately under the title. The numbers reflect accepted
(merged) changes. They aren't incremented during the draft writing/editing/approval process.

This ADR serves as a working example of our adapted format.

### Process for creating and approving

We will start with the same process described for the website team above.
An ADR will be considered accepted when its pull request has been merged.
What we will have to work out 
as we go along is how formal the PR review process should be 
to determine when we merge the ADR.
(If we ever want to formalize that review/approval process, it could be added here
and that would constitute a change to the major version number for this ADR.)

## Change log

- 1.0, December 2026, initial version