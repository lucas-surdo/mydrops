# My Drops - Token Drop Platform

A decentralized application for creating and managing token drops on various blockchain networks, built on the Internet Computer Protocol (ICP).

## Overview

My Drops allows users to:
- View active and upcoming token drops across different blockchain networks
- Create their own token drops with customizable parameters
- Subscribe to token drops of interest
- Receive notifications about token drops

## Project Structure

```
My Drops/
├── backend/           # Motoko backend code
│   └── main.mo        # Main canister code
├── frontend/          # React frontend application
│   ├── src/
│   │   ├── components/  # React components
│   │   ├── mockData.js  # Mock data for development
│   │   └── App.jsx      # Main application component
│   └── assets/        # Static assets
└── dfx.json           # DFX configuration
```

## Development Setup

### Prerequisites

- Node.js and npm
- DFX SDK (for ICP development)

### Running the Frontend (Mock Mode)

The frontend is configured to run with mock data, allowing development without the ICP backend:

```bash
cd frontend
npm install
npm run dev
```

This will start a development server with mock data simulating the backend responses.

### Running with ICP Backend

To run with the actual ICP backend:

1. Start the local ICP replica:
```bash
dfx start --clean
```

2. Deploy the canisters:
```bash
dfx deploy
```

3. Run the frontend:
```bash
cd frontend
npm run dev
```

## Features

- **Authentication**: Login with Internet Identity
- **Token Drops**: View, create, and manage token drops
- **Notifications**: Receive updates about token drops you're interested in
- **Multi-network Support**: Create drops for various blockchain networks

## License

MIT
