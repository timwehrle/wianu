import type { AssetPath } from '$app/types';

export type StreamingService = {
	slug: string;
	name: string;
	provider: string;
	domain: string;
	setup: 'preset' | 'manual';
	title: string;
	description: string;
	intro: string;
	benefitsHeading: string;
	preview: {
		image: Extract<AssetPath, `previews/${string}.jpg`>;
		feature: string;
		alt: string;
	};
	benefits: { title: string; text: string }[];
	faq: { question: string; answer: string }[];
};

export const services: StreamingService[] = [
	{
		slug: 'netflix',
		name: 'Netflix',
		provider: 'Netflix',
		domain: 'netflix.com',
		setup: 'preset',
		title: 'Watch Netflix on Mac with Wianu',
		description:
			'Watch Netflix in Wianu for macOS. See your episode progress in the sidebar, return to a series and search for your next show without opening a browser tab.',
		intro:
			"Halfway through an episode? See where you left off in Wianu's sidebar and jump straight back into Netflix.",
		benefitsHeading: 'Close the tab. Keep your place.',
		preview: {
			image: 'previews/continue-watching.jpg',
			feature: 'Continue Watching',
			alt: "Wianu's Continue Watching sidebar showing sample Netflix episodes and their progress"
		},
		benefits: [
			{
				title: 'See how far you got',
				text: 'Check the season, episode and progress bar under Continue Watching before you press play.'
			},
			{
				title: 'Switch between shows',
				text: 'Your Netflix shows stay in the sidebar while you browse other services. Pick one to open it again.'
			},
			{
				title: 'Search just Netflix',
				text: "Type “netflix: Dark” in Wianu to narrow your search to Netflix. Leave out the show's name to browse."
			}
		],
		faq: [
			{
				question: 'Can I download Netflix episodes to watch offline?',
				answer:
					"No. Wianu streams through the Netflix website, so you'll need an internet connection to watch."
			},
			{
				question: 'Can I start on my TV and continue on my Mac?',
				answer:
					'Yes. Netflix keeps track of your progress. Choose the same Netflix profile on both devices, then refresh Continue Watching in Wianu.'
			},
			{
				question: 'Do I need a Netflix subscription?',
				answer:
					"Yes. Sign in with your existing Netflix account. Wianu doesn't include a subscription."
			}
		]
	},
	{
		slug: 'disney-plus',
		name: 'Disney+',
		provider: 'Disney',
		domain: 'disneyplus.com',
		setup: 'preset',
		title: 'Watch Disney+ on Mac with Wianu',
		description:
			'Watch Disney+ on your Mac and plan movie night in Wianu. Save films from different services to one watchlist and return to Disney+ series from the sidebar.',
		intro:
			'Save a Disney+ favorite next to that film a friend recommended. When movie night comes around, your picks are all in one place.',
		benefitsHeading: 'One watchlist across your services.',
		preview: {
			image: 'previews/watchlist.jpg',
			feature: 'Watchlist',
			alt: "Wianu's watchlist with sample films, release years and the Add Movie button"
		},
		benefits: [
			{
				title: 'Save a recommendation',
				text: 'Choose Add Movie and enter the title. You can decide where to stream it later.'
			},
			{
				title: 'Bring your list along',
				text: 'Already keeping a watchlist on Letterboxd? Import it into Wianu and add new Disney+ picks as you find them.'
			},
			{
				title: 'Come back to a series',
				text: 'Only have time for an episode? Pick up a Disney+ series from Continue Watching in the sidebar.'
			}
		],
		faq: [
			{
				question: 'How do I switch Disney+ profiles?',
				answer:
					'Open Disney+ in Wianu and choose a profile just as you would on the Disney+ website. Your Disney+ viewing restrictions still apply.'
			},
			{
				question: 'Does Wianu sync with my Disney+ Watchlist?',
				answer:
					'No. Wianu saves your list on your Mac. You can add or remove a film without changing your Disney+ Watchlist.'
			},
			{
				question: 'Why am I seeing the wrong Disney+ episodes?',
				answer:
					"Check which profile is active on Disney+ in Wianu. Once you've selected yours, refresh the Disney+ section under Continue Watching."
			}
		]
	},
	{
		slug: 'prime-video',
		name: 'Prime Video',
		provider: 'Amazon',
		domain: 'primevideo.com',
		setup: 'preset',
		title: 'Watch Amazon Prime Video on Mac with Wianu',
		description:
			'Search Prime Video and your other streaming services together on Mac. See where a movie is available before you rent it, then open Prime Video in Wianu.',
		intro:
			"Before you rent a movie on Prime Video, see where else it's streaming. Wianu searches all your services at once.",
		benefitsHeading: 'Skip the hunt through open tabs.',
		preview: {
			image: 'previews/search.jpg',
			feature: 'Search across services',
			alt: "Sample results for “Vela” in Wianu's My services search, with a service listed beside each title"
		},
		benefits: [
			{
				title: 'Look up a movie once',
				text: "Type “mine: Dune” in Wianu to search the services you've added. Look beside the title to see which services carry it."
			},
			{
				title: 'Check before you rent',
				text: 'Found the film on another service? Open it there to check whether your subscription covers it.'
			},
			{
				title: 'Open Prime Video',
				text: 'Browse Prime Video from the sidebar or go straight to an unfinished episode in Continue Watching.'
			}
		],
		faq: [
			{
				question: 'Does Wianu include Amazon Prime or rentals?',
				answer:
					'No. Sign in with your Amazon account. Prime Video shows which titles are included in your plan and which cost extra.'
			},
			{
				question: 'Which Prime Video website should I use?',
				answer:
					'Start with primevideo.com. If you usually watch on a regional Amazon site, choose Add Site and enter the address you use in your browser.'
			},
			{
				question: 'Can I watch Prime Video offline in Wianu?',
				answer:
					"No. You'll need an internet connection to stream. Adding a film to your watchlist saves the title for later without downloading the video."
			}
		]
	},
	{
		slug: 'hbo-max',
		name: 'HBO Max',
		provider: 'HBO Max',
		domain: 'www.hbomax.com',
		setup: 'manual',
		title: 'Watch HBO Max on Mac with Wianu',
		description:
			"Add HBO Max to Wianu on your Mac. See which episodes you've started, check your progress and return to a series from the Continue Watching sidebar.",
		intro:
			"A week between episodes can feel like a long time. Open Wianu's sidebar to see where you left off on HBO Max.",
		benefitsHeading: 'Keep track of a few series at once.',
		preview: {
			image: 'previews/hbo-max.jpg',
			feature: 'Continue Watching',
			alt: "Wianu's HBO Max sidebar showing episode numbers and progress for three fictional titles"
		},
		benefits: [
			{
				title: 'Find your episode',
				text: 'Expand HBO Max under Continue Watching to see the season and episode you started. Select a title to open it on HBO Max.'
			},
			{
				title: "See what's nearly finished",
				text: "The progress bars show how much you've watched when HBO Max provides that information."
			},
			{
				title: 'Save a film for later',
				text: 'Spotted a film while browsing HBO Max? Use Add Movie to keep it on your Mac watchlist alongside picks from other services.'
			}
		],
		faq: [
			{
				question: "Why isn't HBO Max listed during setup?",
				answer:
					"HBO Max works with Wianu, but it isn't one of the preset sites. Choose Add Other Website… and enter www.hbomax.com. You can leave the Search URL blank."
			},
			{
				question: 'How do I update Continue Watching after switching profiles?',
				answer:
					'Open HBO Max in Wianu and choose your profile. In the sidebar, move the pointer over HBO Max under Continue Watching and click the refresh button.'
			},
			{
				question: 'Can I download HBO Max shows on my Mac?',
				answer:
					"Wianu opens the HBO Max website for streaming. You'll need an internet connection to watch, even if a title is on your watchlist."
			}
		]
	}
];
