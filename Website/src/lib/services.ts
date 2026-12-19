import type { AssetPath } from '$app/types';

type PreviewImage = Extract<AssetPath, `previews/${string}.jpg`>;

export type StreamingService = {
	slug: string;
	name: string;
	provider: string;
	domain: string;
	setup: 'preset' | 'manual';
	title: string;
	description: string;
	intro: string;
	demo: {
		queue: { title: string; episode?: string; progress: number }[];
	};
	feature: {
		heading: string;
		image: PreviewImage;
		text: string;
		alt: string;
	};
	faq: { question: string; answer: string }[];
};

export const services: StreamingService[] = [
	{
		slug: 'netflix',
		demo: {
			queue: [
				{
					title: 'A Signal from June',
					episode: 'Season 2, Episode 4',
					progress: 66
				},
				{ title: 'The Quiet Observatory', progress: 34 }
			]
		},
		name: 'Netflix',
		provider: 'Netflix',
		domain: 'netflix.com',
		setup: 'preset',
		title: 'Watch Netflix on Mac with Wianu',
		description:
			'Watch Netflix in Wianu for macOS. See your episode progress in the sidebar, return to a series and search for your next show without opening a browser tab.',
		intro: 'Pick up where you left off, right from your sidebar.',
		feature: {
			image: 'previews/continue-watching.jpg',
			heading: 'Close the tab. Keep your place.',
			text: 'Your Netflix shows stay in the sidebar while you browse other services. Choose an episode under Continue Watching to open it on Netflix.',
			alt: 'Season, episode and playback progress in the Netflix section of Wianu.'
		},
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
		demo: {
			queue: [
				{
					title: 'The Lantern Atlas',
					episode: 'Season 2, Episode 4',
					progress: 42
				},
				{ title: 'Blue Hour in Bellwick', progress: 58 }
			]
		},
		name: 'Disney+',
		provider: 'Disney',
		domain: 'disneyplus.com',
		setup: 'preset',
		title: 'Watch Disney+ on Mac with Wianu',
		description:
			'Watch Disney+ on your Mac and plan movie night in Wianu. Save films from different services to one watchlist and return to Disney+ series from the sidebar.',
		intro: 'One watchlist for everything you want to watch.',
		feature: {
			image: 'previews/watchlist.jpg',
			heading: 'Save it for movie night.',
			text: 'Use Add Movie to save a Disney+ favorite alongside a film a friend recommended. Already have a Letterboxd watchlist? Import it into Wianu.',
			alt: 'A list of saved films and the Add Movie button in Wianu.'
		},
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
		demo: {
			queue: [
				{ title: 'Vela Station', episode: 'Season 2, Episode 4', progress: 77 },
				{ title: 'Seven Roads to Vela', progress: 23 }
			]
		},
		name: 'Prime Video',
		provider: 'Amazon',
		domain: 'primevideo.com',
		setup: 'preset',
		title: 'Watch Amazon Prime Video on Mac with Wianu',
		description:
			'Search Prime Video and your other streaming services together on Mac. See where a movie is available before you rent it, then open Prime Video in Wianu.',
		intro: 'Find out where a film is streaming before you rent it.',
		feature: {
			image: 'previews/search.jpg',
			heading: 'Search once. Check your services.',
			text: "Type “mine:” followed by a film title to search the services you've added. Open a result to check whether your plan covers it.",
			alt: 'Wianu search results with the streaming service beside each title.'
		},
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
		demo: {
			queue: [
				{
					title: 'The Last Matinee',
					episode: 'Season 2, Episode 4',
					progress: 33
				},
				{ title: 'North of Midnight', progress: 67 }
			]
		},
		name: 'HBO Max',
		provider: 'HBO Max',
		domain: 'www.hbomax.com',
		setup: 'manual',
		title: 'Watch HBO Max on Mac with Wianu',
		description:
			"Add HBO Max to Wianu on your Mac. See which episodes you've started, check your progress and return to a series from the Continue Watching sidebar.",
		intro: "Keep every series you're following within reach.",
		feature: {
			image: 'previews/hbo-max.jpg',
			heading: 'A week between episodes?',
			text: 'Expand HBO Max in Continue Watching to find your episode. When HBO Max shares your progress, the bar beneath each title shows how far you got.',
			alt: "Three series and their progress bars in Wianu's HBO Max sidebar."
		},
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
